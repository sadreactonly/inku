#include "fbink.h"
#include <stdio.h>

// Keep FBInk's version-specific config layout on the C side.
int ink_show_text(const char *text) {
    FBInkConfig config = {
        .is_centered = true,
        .is_halfway = true,
        .is_cleared = true,
    };
    int fd = fbink_open();
    if (fd < 0) {
        return fd;
    }
    int result = fbink_init(fd, &config);
    if (result == 0) {
        fprintf(stderr, "Ink probe v2: clearing screen before text\n");
        result = fbink_print(fd, text, &config);
    }
    int closed = fbink_close(fd);
    return result < 0 ? result : closed;
}
