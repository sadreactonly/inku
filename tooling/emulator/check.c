// Guest-side ABI checks, run before the launcher in headless tests only.
#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/fb.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/ioctl.h>
#include <unistd.h>
#include <time.h>
#include "panel.h"

int main(void) {
    int fd = open("/dev/fb0", O_RDWR);
    assert(fd >= 0);
    struct fb_fix_screeninfo fix;
    struct fb_var_screeninfo var;
    assert(ioctl(fd, FBIOGET_FSCREENINFO, &fix) == 0);
    assert(!strcmp(fix.id, "hwtcon_v2") && fix.smem_len == 4314624 &&
           fix.line_length == 1272 && fix.visual == FB_VISUAL_MONO10);
    unsigned char *buf = mmap(NULL, fix.smem_len, PROT_READ|PROT_WRITE, MAP_SHARED, fd, 0);
    assert(buf != MAP_FAILED);
    buf[fix.smem_len-1] = 0;
    assert(buf[0] == 255);
    munmap(buf, fix.smem_len);
    assert(ioctl(fd, FBIOGET_VSCREENINFO, &var) == 0);
    assert(var.yres_virtual == 3392 && var.width == 107 && var.height == 144);
    for (int gray = 2; gray >= 0; gray--) {
        var.grayscale = gray;
        assert(ioctl(fd, FBIOPUT_VSCREENINFO, &var) == (gray ? 0 : -1));
        assert(ioctl(fd, FBIOGET_VSCREENINFO, &var) == 0);
        assert(var.grayscale == (gray ? gray : 1));
    }
    for (int i = 1; i >= 0; i--) {
        unsigned flags = 0x80000000u | i;
        assert(ioctl(fd, INK_SET_FLAGS, &flags) == 0);
        assert(ioctl(fd, INK_GET_FLAGS, &flags) == 0 && flags == (unsigned)i);
    }
    struct update u = {.width = W+1, .height = 1, .marker = 1};
    assert(ioctl(fd, INK_SEND, &u) == -1 && errno == EINVAL);
    struct marker_data m = {.marker = 1, .collision = 1};
    assert(ioctl(fd, INK_COMPLETE, &m) == -1 && errno == ENOENT);
    u.width = 1;
    u.waveform = 18;
    assert(ioctl(fd, INK_SEND, &u) == -1 && errno == EINVAL);
    u.waveform = 257;
    u.mode = 2;
    assert(ioctl(fd, INK_SEND, &u) == -1 && errno == EINVAL);
    u.mode = 0;
    assert(ioctl(fd, INK_SEND, &u) == 0);
    assert(ioctl(fd, INK_SUBMITTED, &m.marker) == 0);
    // The test host models a delayed first refresh. A synchronous SEND
    // would incorrectly consume that delay before the completion wait.
    struct timespec start, end;
    assert(clock_gettime(CLOCK_MONOTONIC, &start) == 0);
    assert(ioctl(fd, INK_COMPLETE, &m) == 0 && m.collision == 0);
    assert(clock_gettime(CLOCK_MONOTONIC, &end) == 0);
    assert((end.tv_sec-start.tv_sec)*1000 + (end.tv_nsec-start.tv_nsec)/1000000 >= 20);
    close(fd);
}
