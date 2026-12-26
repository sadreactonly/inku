// Keep the current async Dart input loop active with the same scripted taps.
// ink_tap starts each ready_us measurement at delivery, as in Quick Native.
#include "../counter.c"

int ink_poll_tap(void) {
    struct pollfd input = {.fd = touch, .events = POLLIN};
    int ready = poll(&input, 1, 0);
    if (ready == 0 || (ready < 0 && errno == EINTR)) return -3;
    if (ready < 0 || !(input.revents & POLLIN)) return -2;
    return ink_tap();
}

#define INK_INPUT_FD touch
#define INK_INPUT_TIMEOUT (-1)
#include "../../packages/ink_ui/native/input_wait.h"
