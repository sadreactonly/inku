// One-shot readiness notifications. Only the Dart thread consumes touch data.
// Closing the command pipe interrupts both an armed poll and an idle read.
#pragma once
#include <errno.h>
#include <poll.h>
#include <pthread.h>
#include <unistd.h>

static int commands[2] = {-1, -1};
static pthread_t watcher;
static void (*notify_input)(void);

static void *wait_for_input(void *unused) {
    (void)unused;
    for (;;) {
        int timeout;
        ssize_t n;
        do {
            n = read(commands[0], &timeout, sizeof timeout);
        } while (n < 0 && errno == EINTR);
        if (n != sizeof timeout) return NULL;
        struct pollfd fds[] = {
            {.fd = commands[0], .events = POLLIN},
            {.fd = INK_INPUT_FD, .events = POLLIN}
        };
        int ready = poll(fds, 2, timeout);
        if (ready > 0 && fds[0].revents) return NULL;
        // On timeout or interruption let the input decoder recheck its
        // absolute deadline. A release and a hold use the same wake path.
        notify_input();
    }
}

int ink_watch_start(void (*callback)(void)) {
    if (!callback || commands[0] != -1 || pipe(commands) != 0) return -1;
    notify_input = callback;
    if (pthread_create(&watcher, NULL, wait_for_input, NULL) == 0) return 0;
    close(commands[0]);
    close(commands[1]);
    commands[0] = commands[1] = -1;
    return -1;
}

int ink_watch_arm(void) {
    int timeout = INK_INPUT_TIMEOUT;
    ssize_t n;
    do {
        n = write(commands[1], &timeout, sizeof timeout);
    } while (n < 0 && errno == EINTR);
    return n == sizeof timeout ? 0 : -1;
}

void ink_watch_stop(void) {
    if (commands[0] == -1) return;
    close(commands[1]);
    pthread_join(watcher, NULL);
    close(commands[0]);
    commands[0] = commands[1] = -1;
    notify_input = NULL;
}
#undef INK_INPUT_FD
#undef INK_INPUT_TIMEOUT
