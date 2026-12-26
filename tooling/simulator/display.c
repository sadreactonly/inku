// Host bridge. Publish complete, immutable frames so AppKit never sees torn rows.
#include "font8x8_basic.h"
#include <limits.h>
#include <poll.h>
#include <errno.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { W = 1272, H = 1696 };
static unsigned char pixels[W * H];
static char frame[PATH_MAX], pending[PATH_MAX];

unsigned char *ink_start(void) {
    const char *dir = getenv("INK_SESSION");
    if (!dir || snprintf(frame, sizeof frame, "%s/frame", dir) >= PATH_MAX ||
        snprintf(pending, sizeof pending, "%s/pending", dir) >= PATH_MAX)
        return NULL;
    memset(pixels, 255, sizeof pixels);
    return pixels;
}

const unsigned char *ink_font(void) { return &font8x8_basic[0][0]; }

int ink_refresh(int x, int y, int w, int h) {
    FILE *f = fopen(pending, "wb");
    if (!f) return -1;
    int ok = fprintf(f, "%d %d %d %d\n", x, y, w, h) > 0 &&
             fwrite(pixels, 1, sizeof pixels, f) == sizeof pixels;
    if (fclose(f) || !ok) return -1;
    return rename(pending, frame);
}

int ink_tap(void) {
    int x, y;
    while (scanf("%d %d", &x, &y) == 2) {
        if (x >= 0 && x < W && y >= 0 && y < H) return y * W + x;
    }
    return -1;
}

void ink_close(void) {}

int ink_poll_tap(void) {
    static char line[64];
    static size_t used;
    struct pollfd input = {.fd = STDIN_FILENO, .events = POLLIN};
    for (;;) {
        int ready = poll(&input, 1, 0);
        if (!ready || (ready < 0 && errno == EINTR)) return -3;
        if (ready < 0) return -2;
        char c;
        ssize_t n = read(STDIN_FILENO, &c, 1);
        if (n <= 0) return n == 0 ? -1 : -2;
        if (c != '\n') {
            if (used == sizeof(line) - 1) return -2;
            line[used++] = c;
            continue;
        }
        line[used] = 0;
        used = 0;
        int x, y;
        if (sscanf(line, "%d %d", &x, &y) == 2 &&
            x >= 0 && x < W && y >= 0 && y < H) return y * W + x;
    }
}

#define INK_INPUT_FD STDIN_FILENO
#define INK_INPUT_TIMEOUT (-1)
#include "../../packages/ink_ui/native/input_wait.h"
