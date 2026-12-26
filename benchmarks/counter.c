// Benchmark-only adapter for both counter binaries. A timer takes the place
// of the touch descriptor in Flutter's poll loop and Ink UI's blocking tap.
#include <stdatomic.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <sys/timerfd.h>
#define ink_start device_start
#define ink_close device_close
#define ink_refresh device_refresh
#define ink_tap device_tap
#include "../packages/ink_ui/native/counter.c"
#undef ink_tap
#undef ink_refresh
#undef ink_close
#undef ink_start

#ifdef STARTUP_BENCH
static const char actions[] = "C";
#elif defined(READER)
#ifdef PRESSURE_BENCH
static const char actions[] = "NNNNNNNNN" "NNNNNNNNN" "NNNNNNNNN" "BNBNBBBBJC";
#define TURNS 28
#elif defined(SHELF_BENCH)
static const char actions[] = "NNNNNNBBBBBBJJJC";
#define TURNS 12
#elif defined(QUICK_BENCH)
static const char actions[] = "NNNNNNBBBBBBMMFFDDJC";
#define TURNS 12
#else
#define TURNS 100
#define TEN_NEXT "NNNNNNNNNN"
#define TEN_BACK "BBBBBBBBBB"
static const char actions[] = TEN_NEXT TEN_NEXT TEN_NEXT TEN_NEXT TEN_NEXT
    TEN_BACK TEN_BACK TEN_BACK TEN_BACK TEN_BACK "MMFFDDJC";
#endif
static unsigned char *screen;
#else
static const char actions[] = "++++++++++--R--+RC";
#endif
static int input_fd = -1, dry;
static atomic_int step;
static atomic_bool presented;
static atomic_llong start_us, cpu_start;
static long long idle_start, idle_cpu;

static long long micros(clockid_t clock) {
    struct timespec t;
    clock_gettime(clock, &t);
    return t.tv_sec * 1000000LL + t.tv_nsec / 1000;
}

static void schedule(int ms) {
    struct itimerspec timer = {.it_value = {ms / 1000, (ms % 1000) * 1000000L}};
    if (timerfd_settime(touch, 0, &timer, NULL)) {
        perror("timer");
        exit(2);
    }
}

unsigned char *ink_start(void) {
    dry = getenv("BENCH_DRY") != NULL;
    unsigned char *buffer = dry ? calloc(WIDTH, HEIGHT) : device_start();
    if (!buffer)
        return NULL;
#ifdef READER
    screen = buffer;
#endif
    input_fd = touch;
    touch = timerfd_create(CLOCK_MONOTONIC, TFD_CLOEXEC);
    if (touch < 0) {
        touch = input_fd;
        device_close();
        return NULL;
    }
    start_us = getenv("START_US") ? atoll(getenv("START_US"))
                                  : micros(CLOCK_MONOTONIC);
    schedule(30000);
    return buffer;
}

int ink_refresh(int x, int y, int w, int h) {
    long long ready = micros(CLOCK_MONOTONIC);
    long long cpu = micros(CLOCK_PROCESS_CPUTIME_ID);
    int rc = dry ? 0 : device_refresh(x, y, w, h);
    long long done = micros(CLOCK_MONOTONIC);
    int i = step;
    if (rc < 0 || i >= (int)sizeof(actions) - 1)
        return rc;
    printf("sample %d %c ready_us=%lld submit_us=%lld cpu_us=%lld pixels=%d\n",
           i, i ? actions[i - 1] : 'S', ready - start_us, done - ready,
           cpu - cpu_start, w * h);
#ifdef READER
    if (i % (TURNS / 2) == 0) {
        struct rusage usage;
        getrusage(RUSAGE_SELF, &usage);
        printf("memory step=%d peak_kib=%ld", i, usage.ru_maxrss);
        FILE *stats = fopen("/proc/self/statm", "r");
        long resident;
        if (stats) {
            if (fscanf(stats, "%*d %ld", &resident) == 1)
                printf(" rss_kib=%ld", resident * (sysconf(_SC_PAGESIZE) / 1024));
            fclose(stats);
        }
        putchar('\n');
    }
#ifdef PRESSURE_BENCH
    if (dry && (i <= 1 || i >= 23)) {
#else
    if (dry && (i <= 1 || i >= TURNS)) {
#endif
        char name[48];
        snprintf(name, sizeof(name), "page%d.pgm", i);
        FILE *f = fopen(name, "wb");
        if (!f) return -1;
        fprintf(f, "P5\n%d %d\n255\n", WIDTH, HEIGHT);
        fwrite(screen, 1, WIDTH * HEIGHT, f);
        if (fclose(f)) return -1;
    }
#endif
    fflush(stdout);
    if (!i) {
        idle_start = micros(CLOCK_MONOTONIC);
        idle_cpu = micros(CLOCK_PROCESS_CPUTIME_ID);
    }
    presented = true;
#ifdef IDLE_BENCH
    if (!i && !dry) {
        schedule(6000);
        return rc;
    }
#endif
#ifdef STARTUP_BENCH
    schedule(dry ? 30 : 700);
#elif defined(QUICK_BENCH)
#ifdef READER
    schedule(dry ? 30 : i ? 330 : 700);
#else
    schedule(dry ? 30 : i ? 180 : 700);
#endif
#else
    schedule(dry ? 30 : i ? 450 : 3000);
#endif
    return rc;
}

int ink_tap(void) {
    uint64_t ticks;
    while (read(touch, &ticks, sizeof ticks) < 0)
        if (errno != EINTR)
            return -2;
    int i = step;
    if (!atomic_exchange(&presented, false) || i >= (int)sizeof(actions) - 1) {
        fprintf(stderr, "Missing frame at step %d\n", i);
        return -2;
    }
    if (!i)
        printf("idle wall_us=%lld cpu_us=%lld\n",
               micros(CLOCK_MONOTONIC) - idle_start,
               micros(CLOCK_PROCESS_CPUTIME_ID) - idle_cpu);
    int point;
    switch (actions[i]) {
#ifdef SHELF_BENCH
    case 'N': point = 1584 * WIDTH + 1072; break;
    case 'B': point = 1584 * WIDTH + 200; break;
    case 'J': point = 1584 * WIDTH + 636; break;
#elif defined(READER)
    case 'N': point = 1432 * WIDTH + 1028; break;
    case 'B': point = 1432 * WIDTH + 244; break;
    case 'M': point = 1432 * WIDTH + 636; break;
    case 'F': point = 1592 * WIDTH + 636; break;
    case 'D': point = 1592 * WIDTH + 1028; break;
    case 'J': point = 1592 * WIDTH + 244; break;
#else
    case '+':
        point = 1050 * WIDTH + 810;
        break;
    case '-':
        point = 1050 * WIDTH + 450;
        break;
    case 'R':
        point = 1280 * WIDTH + 640;
        break;
#endif
    default:
        point = 120 * WIDTH + 1050;
    }
    schedule(10000);
    step++;
    cpu_start = micros(CLOCK_PROCESS_CPUTIME_ID);
    start_us = micros(CLOCK_MONOTONIC);
    return point;
}

void ink_close(void) {
    struct rusage usage;
    getrusage(RUSAGE_SELF, &usage);
    printf("peak_rss_kib=%ld steps=%d\n", usage.ru_maxrss, (int)step);
    close(touch);
    touch = input_fd;
    device_close();
    fflush(stdout);
}
