// Guest-only Paperwhite 6 device interfaces for the QEMU virt machine.
#include <linux/module.h>
#include <linux/fb.h>
#include <linux/input/mt.h>
#include <linux/miscdevice.h>
#include <linux/poll.h>
#include <linux/proc_fs.h>
#include <linux/vmalloc.h>
#include "panel.h"

static void *pixels;
static u32 grayscale = 1, fast_flags;
static struct input_dev *touch;
static struct update refresh;
static DEFINE_MUTEX(submit);
static DECLARE_WAIT_QUEUE_HEAD(changed);
static bool pending, settling;
static u32 submitted[32];
static unsigned int next_marker;

static int map_pixels(struct file *file, struct vm_area_struct *vma)
{
    if (vma->vm_pgoff || vma->vm_end - vma->vm_start > PAGE_ALIGN(FB_BYTES))
        return -EINVAL;
    return remap_vmalloc_range(vma, pixels, 0);
}

static long panel_ioctl(struct file *file, unsigned int cmd, unsigned long arg)
{
    void __user *ptr = (void __user *)arg;
    struct fb_fix_screeninfo fixed = {
        .id = "hwtcon_v2", .smem_len = FB_BYTES, .line_length = W,
        .visual = FB_VISUAL_MONO10,
    };
    struct fb_var_screeninfo var = {
        .xres = W, .xres_virtual = W, .yres = H, .yres_virtual = 2*H,
        .width = 107, .height = 144, .pixclock = 60000000, .hsync_len = 18, .vsync_len = 1,
        .bits_per_pixel = 8, .grayscale = READ_ONCE(grayscale),
        .red.length = 8, .green.length = 8, .blue.length = 8,
    };
    u32 flags;
    struct update u;
    struct marker_data marker = {};
    unsigned int i;
    long rc;
    switch (cmd) {
    case FBIOGET_FSCREENINFO:
        return copy_to_user(ptr, &fixed, sizeof(fixed)) ? -EFAULT : 0;
    case FBIOGET_VSCREENINFO:
        return copy_to_user(ptr, &var, sizeof(var)) ? -EFAULT : 0;
    case FBIOPUT_VSCREENINFO: {
        struct fb_var_screeninfo req;
        if (copy_from_user(&req, ptr, sizeof(req))) return -EFAULT;
        if (req.rotate || req.bits_per_pixel != 8 ||
            (req.grayscale != 1 && req.grayscale != 2) ||
            memcmp(&req.red, &var.red, sizeof(var.red)) ||
            memcmp(&req.green, &var.green, sizeof(var.green)) ||
            memcmp(&req.blue, &var.blue, sizeof(var.blue)) ||
            memcmp(&req.transp, &var.transp, sizeof(var.transp))) return -EINVAL;
        var.grayscale = req.grayscale;
        if ((req.activate & FB_ACTIVATE_MASK) != FB_ACTIVATE_TEST)
            WRITE_ONCE(grayscale, req.grayscale);
        return copy_to_user(ptr, &var, sizeof(var)) ? -EFAULT : 0;
    }
    case INK_SET_FLAGS:
        if (get_user(flags, (u32 __user *)ptr)) return -EFAULT;
        if ((flags >> 24) == 0x80) WRITE_ONCE(fast_flags, flags & 0xff);
        return 0;
    case INK_GET_FLAGS:
        return put_user(READ_ONCE(fast_flags), (u32 __user *)ptr);
    case INK_SUBMITTED:
    case INK_COMPLETE:
        if (copy_from_user(&marker.marker, ptr, sizeof(marker.marker))) return -EFAULT;
        // A submitted rectangle can still be settling on the display.
        if (mutex_lock_interruptible(&submit)) return -ERESTARTSYS;
        if (cmd == INK_COMPLETE && marker.marker == refresh.marker) {
            rc = wait_event_interruptible_timeout(changed, !READ_ONCE(settling), 5*HZ);
            if (rc <= 0) {
                mutex_unlock(&submit);
                return rc ? rc : -ETIMEDOUT;
            }
        }
        rc = -ENOENT;
        for (i = 0; i < ARRAY_SIZE(submitted); i++) {
            if (marker.marker && submitted[i] == marker.marker) {
                rc = 0;
                break;
            }
        }
        mutex_unlock(&submit);
        if (!rc && cmd == INK_COMPLETE && copy_to_user(ptr, &marker, sizeof(marker)))
            return -EFAULT;
        return rc;
    case INK_SEND:
        if (copy_from_user(&u, ptr, sizeof(u))) return -EFAULT;
        if (u.mode > 1 || (u.waveform > 17 && u.waveform != 257)) return -EINVAL;
        if ((u.flags & 0x10000) && (u.swipe[0] >= 4 || !u.swipe[1] ||
                                   u.swipe[1] > 60)) return -EINVAL;
        if (!u.width || !u.height || u.left >= W || u.top >= H ||
            u.width > W-u.left || u.height > H-u.top) return -EINVAL;
        // The packaged app may overwrite its buffer immediately after return.
        // Hold submission until the relay has captured this rectangle.
        if (mutex_lock_interruptible(&submit)) return -ERESTARTSYS;
        // Serialize overlapping updates, without blocking drawing during settling.
        rc = wait_event_interruptible_timeout(changed, !READ_ONCE(settling), 5*HZ);
        if (rc <= 0) {
            mutex_unlock(&submit);
            return rc ? rc : -ETIMEDOUT;
        }
        refresh = u;
        smp_store_release(&pending, true);
        wake_up_interruptible(&changed);
        rc = wait_event_interruptible_timeout(changed, !smp_load_acquire(&pending), 5*HZ);
        WRITE_ONCE(pending, false);
        if (rc > 0) submitted[next_marker++ % ARRAY_SIZE(submitted)] = u.marker;
        mutex_unlock(&submit);
        return rc > 0 ? 0 : (rc ? rc : -ETIMEDOUT);
    default:
        return -ENOTTY;
    }
}

static __poll_t control_poll(struct file *file, poll_table *wait)
{
    poll_wait(file, &changed, wait);
    return READ_ONCE(pending) ? EPOLLIN : 0;
}

static ssize_t control_read(struct file *file, char __user *dst, size_t n, loff_t *off)
{
    if (n != sizeof(refresh)) return -EINVAL;
    if (!smp_load_acquire(&pending)) return -EAGAIN;
    return copy_to_user(dst, &refresh, n) ? -EFAULT : n;
}

static long control_ioctl(struct file *file, unsigned int cmd, unsigned long arg)
{
    struct tap p;
    if (cmd == INK_CAPTURED) {
        WRITE_ONCE(settling, true);
        smp_store_release(&pending, false);
        wake_up_interruptible(&changed);
        return 0;
    }
    if (cmd == INK_ACK) {
        WRITE_ONCE(settling, false);
        wake_up_interruptible(&changed);
        return 0;
    }
    if (cmd != INK_TAP) return -ENOTTY;
    if (copy_from_user(&p, (void __user *)arg, sizeof(p))) return -EFAULT;
    if (p.x < 0 || p.x >= W || p.y < 0 || p.y >= H) return -EINVAL;
    input_mt_slot(touch, 0);
    input_mt_report_slot_state(touch, MT_TOOL_FINGER, true);
    input_report_abs(touch, ABS_MT_POSITION_X, p.x);
    input_report_abs(touch, ABS_MT_POSITION_Y, p.y);
    input_report_key(touch, BTN_TOUCH, 1);
    input_sync(touch);
    input_mt_report_slot_state(touch, MT_TOOL_FINGER, false);
    input_report_key(touch, BTN_TOUCH, 0);
    input_sync(touch);
    return 0;
}

static int panel_release(struct inode *inode, struct file *file)
{
    // Let the final restoration reach the host before the launcher shuts down.
    wait_event_interruptible_timeout(changed, !READ_ONCE(settling), 5*HZ);
    return 0;
}

static const struct file_operations panel_ops = {
    .owner = THIS_MODULE, .mmap = map_pixels, .release = panel_release, .unlocked_ioctl = panel_ioctl,
};
static const struct file_operations control_ops = {
    .owner = THIS_MODULE, .poll = control_poll, .read = control_read,
    .unlocked_ioctl = control_ioctl,
};
static struct miscdevice fb = { .minor = MISC_DYNAMIC_MINOR, .name = "fb0", .fops = &panel_ops };
static struct miscdevice ctl = { .minor = MISC_DYNAMIC_MINOR, .name = "inkctl", .fops = &control_ops };

static int identity(struct seq_file *s, void *unused)
{
    seq_puts(s, "G0033X0000000000\n");
    return 0;
}

static int __init panel_init(void)
{
    int rc = -ENOMEM;
    pixels = vmalloc_user(PAGE_ALIGN(FB_BYTES));
    if (!pixels) return rc;
    memset(pixels, 255, FB_BYTES);
    touch = input_allocate_device();
    if (!touch) goto free_screen;
    touch->name = "pt_mt";
    touch->id.bustype = BUS_VIRTUAL;
    input_set_capability(touch, EV_KEY, BTN_TOUCH);
    input_set_abs_params(touch, ABS_MT_POSITION_X, 0, W-1, 0, 0);
    input_set_abs_params(touch, ABS_MT_POSITION_Y, 0, H-1, 0, 0);
    rc = input_mt_init_slots(touch, 1, INPUT_MT_DIRECT);
    if (rc) goto free_input;
    rc = input_register_device(touch);
    if (rc) goto free_input;
    rc = misc_register(&fb);
    if (rc) goto unregister;
    rc = misc_register(&ctl);
    if (rc) goto remove_fb;
    if (proc_create_single("usid", 0444, NULL, identity)) return 0;
    rc = -ENOMEM;
    misc_deregister(&ctl);
remove_fb:
    misc_deregister(&fb);
unregister:
    input_unregister_device(touch);
    goto free_screen;
free_input:
    input_free_device(touch);
free_screen:
    vfree(pixels);
    return rc;
}

static void __exit panel_exit(void)
{
    remove_proc_entry("usid", NULL);
    misc_deregister(&ctl);
    misc_deregister(&fb);
    input_unregister_device(touch);
    vfree(pixels);
}
module_init(panel_init);
module_exit(panel_exit);
MODULE_LICENSE("GPL");
