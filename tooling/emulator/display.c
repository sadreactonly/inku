// Forward kernel refresh requests to the Mac and inject taps through Linux input.
#include <fcntl.h>
#include <linux/fb.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>
#include "panel.h"

extern int compress2(unsigned char *, unsigned long *, const unsigned char *,
                     unsigned long, int);
static unsigned char rect[W*H], packet[W*H+4096];

int main(void) {
    int fb = open("/dev/fb0", O_RDONLY);
    int ctl = open("/dev/inkctl", O_RDWR);
    unsigned char *pixels = mmap(NULL, W*H, PROT_READ, MAP_SHARED, fb, 0);
    if (pixels == MAP_FAILED || ctl < 0) { perror("panel"); return 1; }
    struct pollfd fds[] = {{ctl, POLLIN, 0}, {STDIN_FILENO, POLLIN, 0}};
    setvbuf(stdin, NULL, _IONBF, 0);
    unsigned marker = 0;
    while (poll(fds, 2, -1) > 0) {
        if (fds[0].revents & POLLIN) {
            struct update u;
            if (read(ctl, &u, sizeof u) != sizeof u) return 1;
            unsigned x = u.left, y = u.top, w = u.width, h = u.height;
            for (unsigned i=0; i<h; i++) memcpy(rect+i*w, pixels+(i+y)*W+x, w);
            struct fb_var_screeninfo info;
            unsigned fast;
            if (ioctl(fb, FBIOGET_VSCREENINFO, &info) || ioctl(fb, INK_GET_FLAGS, &fast)) return 1;
            if (ioctl(ctl, INK_CAPTURED)) return 1;
            unsigned long len = sizeof packet;
            if (compress2(packet, &len, rect, w*h, 1)) return 1;
            printf("INK_RECT %u %u %u %u %lu %u %u %u %u %u %u\n",
                   x, y, w, h, len, u.marker, u.waveform, u.mode, u.flags, info.grayscale, fast);
            if (fwrite(packet, 1, len, stdout) != len || fflush(stdout)) return 1;
            // Stop polling the pending request until the panel settles.
            marker = u.marker;
            fds[0].events = 0;
        }
        if (fds[1].revents & POLLIN) {
            struct tap p;
            char line[64];
            if (!fgets(line, sizeof line, stdin)) return 1;
            unsigned done;
            if (sscanf(line, "done %u", &done) == 1) {
                if (!fds[0].events && done == marker) {
                    if (ioctl(ctl, INK_ACK)) return 1;
                    fds[0].events = POLLIN;
                }
                continue;
            }
            if (sscanf(line, "%d %d", &p.x, &p.y) != 2) continue;
            if (p.x == -1) p = (struct tap){1050, 120};
            if (ioctl(ctl, INK_TAP, &p)) perror("touch");
        }
    }
    return 1;
}
