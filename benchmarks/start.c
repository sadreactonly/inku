#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

// Start before exec so dynamic loading and Dart initialization are included.
int main(int argc, char **argv) {
    if (argc < 2)
        return 2;
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    char start[32];
    snprintf(start, sizeof start, "%lld",
             t.tv_sec * 1000000LL + t.tv_nsec / 1000);
    if (!strcmp(argv[1], "--clock")) {
        puts(start);
        return 0;
    }
    setenv("START_US", start, 1);
    if (getenv("BEGIN_US"))
        fprintf(stderr, "exec_us %s\n", start);
    execv(argv[1], argv + 1);
    perror("exec");
    return 1;
}
