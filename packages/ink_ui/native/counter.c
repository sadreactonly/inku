#include "fbink.h"
#include "font8x8/font8x8_basic.h"
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

enum { WIDTH = 1272, HEIGHT = 1696 };
static int display = -1, touch = -1;
static struct input_absinfo axis_x, axis_y;
static FBInkConfig config;

static int open_touch(void) {
    for (int i = 0; i < 32; i++) {
        char path[64], name[128] = {0};
        snprintf(path, sizeof(path), "/dev/input/event%d", i);
        int fd = open(path, O_RDONLY | O_CLOEXEC);
        if (fd < 0) continue;
        if (ioctl(fd, EVIOCGNAME(sizeof(name)), name) < 0 ||
            (strcmp(name, "pt_mt") != 0 && strcmp(name, "fts_ts") != 0)) {
            close(fd);
            continue;
        }
        if (ioctl(fd, EVIOCGABS(ABS_MT_POSITION_X), &axis_x) < 0 ||
            ioctl(fd, EVIOCGABS(ABS_MT_POSITION_Y), &axis_y) < 0 ||
            axis_x.maximum <= axis_x.minimum || axis_y.maximum <= axis_y.minimum ||
            ioctl(fd, EVIOCGRAB, 1) < 0) {
            perror("Touch setup");
            close(fd);
            return -1;
        }
        fprintf(stderr, "%s %s X=%d..%d Y=%d..%d\n", path, name, axis_x.minimum,
                axis_x.maximum, axis_y.minimum, axis_y.maximum);
        return fd;
    }
    fprintf(stderr, "Paperwhite touchscreen unavailable\n");
    return -1;
}

void ink_close(void) {
    // Closing the input descriptor also releases the exclusive grab.
    if (touch >= 0) close(touch);
    if (display >= 0) fbink_close(display);
    touch = display = -1;
}

unsigned char *ink_start(void) {
    display = fbink_open();
    if (display < 0 || fbink_init(display, &config) < 0) goto fail;
    FBInkState state;
    fbink_get_state(&config, &state);
    size_t size;
    unsigned char *pixels = fbink_get_fb_pointer(display, &size);
    if (!pixels || state.bpp != 8 || state.screen_width != WIDTH ||
        state.screen_height != HEIGHT || state.scanline_stride != WIDTH ||
        size < WIDTH * HEIGHT) {
        fprintf(stderr, "Expected portrait Paperwhite 6 Y8 framebuffer\n");
        goto fail;
    }
    touch = open_touch();
    if (touch >= 0) return pixels;
fail:
    ink_close();
    return NULL;
}

const unsigned char *ink_font(void) {
    return &font8x8_basic[0][0];
}

int ink_refresh(int x, int y, int width, int height) {
    FBInkRect rect = {x, y, width, height};
    return fbink_refresh_rect(display, &rect, &config);
}

static int scale(int value, struct input_absinfo axis, int length) {
    return (int)((long long)(value - axis.minimum) * (length - 1) /
                 (axis.maximum - axis.minimum));
}

static long long now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1000LL + ts.tv_nsec / 1000000;
}

// Return a pixel index on release. A long press or a broken input stream exits.
static long long deadline;
static int read_tap(bool blocking) {
    static int x = -1, y = -1, slot = 0;
    static int received_tap = 0;
    static bool down, released;
    if (!received_tap && !deadline) deadline = now_ms() + 60000;
    struct pollfd input = {.fd = touch, .events = POLLIN};
    for (;;) {
        // Recover automatically if this firmware never sends usable touch events.
        int timeout = deadline ? (int)(deadline - now_ms()) : -1;
        if (deadline && timeout <= 0) return -1;
        int ready = poll(&input, 1, blocking ? timeout : 0);
        if (!blocking && ready == 0) return -3;
        if (ready < 0 && errno == EINTR) continue;
        if (ready <= 0) {
            if (ready < 0) perror("Touch poll");
            else fprintf(stderr, "Touch timeout or hold\n");
            return ready < 0 ? -2 : -1;
        }
        struct input_event event;
        ssize_t count = read(touch, &event, sizeof(event));
        if (count < 0 && errno == EINTR) continue;
        if (count != sizeof(event)) return -2;
        if (event.type == EV_ABS && event.code == ABS_MT_SLOT) slot = event.value;
        if (event.type == EV_ABS && slot == 0) {
            if (event.code == ABS_MT_POSITION_X) x = scale(event.value, axis_x, WIDTH);
            if (event.code == ABS_MT_POSITION_Y) y = scale(event.value, axis_y, HEIGHT);
        }
        bool tracking = event.type == EV_ABS && slot == 0 && event.code == ABS_MT_TRACKING_ID;
        bool button = event.type == EV_KEY && event.code == BTN_TOUCH;
        if (tracking || button) {
            if (tracking ? event.value < 0 : event.value == 0) {
                released = down;
            } else if (!down) {
                down = true;
                deadline = now_ms() + 2500;
            }
        }
        if (event.type != EV_SYN) continue;
        if (event.code == SYN_DROPPED) return -2;
        if (event.code == SYN_REPORT && released) {
            if (down && x >= 0 && x < WIDTH && y >= 0 && y < HEIGHT) {
                down = released = false;
                deadline = 0;
                received_tap = 1;
                return y * WIDTH + x;
            }
            down = released = false;
            deadline = received_tap ? 0 : now_ms() + 60000;
        }
    }
}

int ink_tap(void) { return read_tap(true); }

// Benchmark adapters replace ink_tap with scripted interactions.
#ifndef ink_tap
int ink_poll_tap(void) { return read_tap(false); }

static int input_timeout(void) {
    if (!deadline) return -1;
    long long left = deadline - now_ms();
    return left > 0 ? (int)left : 0;
}

#define INK_INPUT_FD touch
#define INK_INPUT_TIMEOUT input_timeout()
#include "input_wait.h"
#endif

int64_t ink_cpu_us(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts) != 0) return -1;
    return (int64_t)ts.tv_sec * 1000000 + ts.tv_nsec / 1000;
}

int ink_wait_panel(void) {
    return fbink_wait_for_complete(display, LAST_MARKER);
}
