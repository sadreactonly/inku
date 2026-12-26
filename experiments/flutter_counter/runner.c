#include "embedder.h"
#include <arm_neon.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <sys/eventfd.h>
#include "counter.c"

static FlutterEngine engine;
static unsigned char *pixels, saved[WIDTH * HEIGHT];
// The device framebuffer is slow to read. Compare against normal RAM and
// only write changed spans to the device. Keep saved intact for exit.
static unsigned char shadow[WIDTH * HEIGHT];
static bool test, closed;
static atomic_int frames;
static atomic_bool failed;
static int wake;
static pthread_t owner;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
typedef struct Job {
    FlutterTask task;
    intptr_t baton;
    bool vsync;
    uint64_t due;
    struct Job *next;
} Job;
static Job *jobs;

static bool on_main(void *data) { return pthread_equal(owner, pthread_self()); }

static void enqueue(Job request) {
    Job *job = malloc(sizeof(*job));
    if (!job) {
        failed = true;
    } else {
        pthread_mutex_lock(&lock);
        Job **at = &jobs;
        while (*at && (*at)->due <= request.due)
            at = &(*at)->next;
        *job = request;
        job->next = *at;
        *at = job;
        pthread_mutex_unlock(&lock);
    }
    // The platform loop checks the queue again before sleeping.
    if (!on_main(NULL))
        eventfd_write(wake, 1);
}

static void post(FlutterTask task, uint64_t due, void *data) {
    enqueue((Job){.task = task, .due = due});
}

// E-Ink has no periodic display vsync. Service requests on the platform
// thread immediately, without scheduling a continuous frame timer.
static void request_frame(void *data, intptr_t baton) {
    enqueue((Job){
        .vsync = true, .baton = baton, .due = FlutterEngineGetCurrentTime()});
}

static FlutterEngineResult signal_frame(intptr_t baton) {
    uint64_t now = FlutterEngineGetCurrentTime();
    return FlutterEngineOnVsync(engine, baton, now, now + 16666667);
}

static uint64_t dispatch_ns;

// Software layer coverage includes the opaque background every frame.
// Reduce 64 bytes per iteration without branching on each pixel.
static inline bool same_row(const uint8_t *a, const uint8_t *b) {
    uint8x16_t d0 = vdupq_n_u8(0), d1 = d0;
    int x = 0;
    for (; x + 64 <= WIDTH; x += 64) {
        uint8x16_t a0 = veorq_u8(vld1q_u8(a + x), vld1q_u8(b + x));
        uint8x16_t a1 = veorq_u8(vld1q_u8(a + x + 16), vld1q_u8(b + x + 16));
        uint8x16_t a2 = veorq_u8(vld1q_u8(a + x + 32), vld1q_u8(b + x + 32));
        uint8x16_t a3 = veorq_u8(vld1q_u8(a + x + 48), vld1q_u8(b + x + 48));
        d0 = vorrq_u8(d0, vorrq_u8(a0, a2));
        d1 = vorrq_u8(d1, vorrq_u8(a1, a3));
    }
    // Cover any remaining bytes with a final overlapping block.
    if (x < WIDTH) {
        for (x = WIDTH - 64; x < WIDTH; x += 16)
            d0 = vorrq_u8(d0, veorq_u8(vld1q_u8(a + x), vld1q_u8(b + x)));
    }
    uint8x16_t d = vorrq_u8(d0, d1);
    return !vget_lane_u64(
        vreinterpret_u64_u8(vorr_u8(vget_low_u8(d), vget_high_u8(d))), 0);
}

static bool present(void *data, const void *buffer, size_t stride,
                    size_t height) {
    const bool y8 = stride == WIDTH;
    if ((!y8 && stride < WIDTH * 4) || height != HEIGHT) {
        failed = true;
        return false;
    }
    uint64_t begin = FlutterEngineGetCurrentTime();
    // The launcher may have changed the visible panel independently of the
    // mapped pixels. Establish the entire first frame before diffing updates.
    const bool first = frames == 0;
    int l = WIDTH, r = -1, t = HEIGHT, b = -1;
    _Static_assert(WIDTH % 8 == 0, "Require complete NEON blocks");
    for (int y = 0; y < HEIGHT; y++) {
        const unsigned char *row = (const unsigned char *)buffer + y * stride;
        unsigned char *old = shadow + y * WIDTH;
        if (!first && y8 && same_row(row, old))
            continue;
        int left = WIDTH, right = -1;
        for (int x = 0; x < WIDTH; x += 8) {
            // The counter is monochrome. Green is identical in BGRA and RGBA.
            uint8x8_t gray =
                y8 ? vld1_u8(row + x) : vld4_u8(row + 4 * x).val[1];
            uint8x8_t diff = veor_u8(gray, vld1_u8(old + x));
            if (!first && !vget_lane_u64(vreinterpret_u64_u8(diff), 0))
                continue;
            vst1_u8(old + x, gray);
            if (left == WIDTH)
                left = x;
            right = x + 7;
        }
        if (right < 0)
            continue;
        memcpy(pixels + y * WIDTH + left, old + left, right - left + 1);
        if (left < l)
            l = left;
        if (right > r)
            r = right;
        if (y < t)
            t = y;
        b = y;
    }
    if (r < 0)
        return true;
    uint64_t end = FlutterEngineGetCurrentTime();
    if (test) {
        char path[64];
        snprintf(path, sizeof(path), "frame%d.pgm", frames);
        FILE *f = fopen(path, "wb");
        if (!f) {
            failed = true;
            return false;
        }
        fprintf(f, "P5\n%d %d\n255\n", WIDTH, HEIGHT);
        fwrite(pixels, 1, sizeof(saved), f);
        fclose(f);
    } else if (ink_refresh(l, t, r - l + 1, b - t + 1) < 0) {
        perror("refresh");
        failed = true;
        return false;
    }
    printf("Frame %d: %d,%d %dx%d before_present_us=%llu copy_us=%llu\n",
           frames + 1, l, t, r - l + 1, b - t + 1,
           (unsigned long long)((begin - dispatch_ns) / 1000),
           (unsigned long long)((end - begin) / 1000));
    frames++;
    if (!on_main(NULL))
        eventfd_write(wake, 1);
    return true;
}

// The counter contains a single Flutter view with no platform layers.
static bool allocate_gray(const FlutterBackingStoreConfig *cfg,
                          FlutterBackingStore *store, void *data) {
    if (cfg->size.width != WIDTH || cfg->size.height != HEIGHT)
        return false;
    void *buffer = calloc(HEIGHT, WIDTH);
    if (!buffer)
        return false;
    store->type = kFlutterBackingStoreTypeSoftware2;
    store->software2 = (FlutterSoftwareBackingStore2){
        .struct_size = sizeof(store->software2),
        .allocation = buffer,
        .row_bytes = WIDTH,
        .height = HEIGHT,
        .user_data = buffer,
        .destruction_callback = free,
        .pixel_format = kFlutterSoftwarePixelFormatGray8};
    return true;
}

static bool collect_gray(const FlutterBackingStore *store, void *data) {
    // The engine invokes the destruction callback after its last reference.
    return true;
}

static bool present_gray(const FlutterPresentViewInfo *view) {
    if (view->layers_count != 1 ||
        view->layers[0]->type != kFlutterLayerContentTypeBackingStore) {
        failed = true;
        eventfd_write(wake, 1);
        return false;
    }
    const FlutterSoftwareBackingStore2 *surface =
        &view->layers[0]->backing_store->software2;
    return present(NULL, surface->allocation, surface->row_bytes,
                   surface->height);
}

static void message(const FlutterPlatformMessage *msg, void *data) {
    // StandardMethodCodec success envelope containing null.
    static const uint8_t success[] = {0, 0};
    bool close_request = !strcmp(msg->channel, "kindle");
    if (close_request)
        closed = true;
    if (msg->response_handle)
        FlutterEngineSendPlatformMessageResponse(
            engine, msg->response_handle, close_request ? success : NULL,
            close_request ? sizeof(success) : 0);
}

static void tap(int x, int y) {
    FlutterPointerPhase phases[] = {kAdd, kDown, kUp, kRemove};
    FlutterPointerEvent events[4] = {0};
    uint64_t us = FlutterEngineGetCurrentTime() / 1000;
    for (int i = 0; i < 4; i++)
        events[i] =
            (FlutterPointerEvent){.struct_size = sizeof(*events),
                                  .phase = phases[i],
                                  .timestamp = us + i,
                                  .x = x,
                                  .y = y,
                                  .device = 1,
                                  .device_kind = kFlutterPointerDeviceKindTouch,
                                  .buttons = i == 1 ? 1 : 0};
    dispatch_ns = FlutterEngineGetCurrentTime();
    if (FlutterEngineSendPointerEvent(engine, events, 4) != kSuccess)
        failed = true;
}

static void loop(void) {
    int taps[][2] = {
        {810, 1050}, {450, 1050}, {450, 1050}, {640, 1280}, {1050, 120}};
    int sent = 0;
    long long deadline = now_ms() + 60000;
    while (!closed && !failed) {
        if (deadline && now_ms() > deadline) {
            puts("Timeout");
            failed = true;
            break;
        }
        if (test && sent < 5 && frames > sent) {
            tap(taps[sent][0], taps[sent][1]);
            sent++;
        }
        int timeout = deadline ? 500 : -1;
        pthread_mutex_lock(&lock);
        Job *job = jobs;
        if (job) {
            uint64_t now = FlutterEngineGetCurrentTime();
            if (job->due <= now) {
                jobs = job->next;
                pthread_mutex_unlock(&lock);
                if ((job->vsync ? signal_frame(job->baton)
                                : FlutterEngineRunTask(engine, &job->task)) !=
                    kSuccess)
                    failed = true;
                free(job);
                continue;
            }
            uint64_t ms = (job->due - now + 999999) / 1000000;
            if (ms < 500 || !deadline)
                timeout = ms > 60000 ? 60000 : (int)ms;
        }
        pthread_mutex_unlock(&lock);
        struct pollfd fds[] = {{wake, POLLIN, 0}, {touch, POLLIN, 0}};
        if (poll(fds, 2, timeout) < 0) {
            if (errno == EINTR)
                continue;
            failed = true;
            break;
        }
        if (fds[0].revents) {
            eventfd_t value;
            eventfd_read(wake, &value);
        }
        if (fds[1].revents) {
            int pos = ink_tap();
            if (pos < 0) {
                failed = pos == -2;
                break;
            }
            deadline = 0;
            tap(pos % WIDTH, pos / WIDTH);
        }
    }
    if (test && (!closed || sent != 5 || frames != 5))
        failed = true;
}

int main(int argc, char **argv) {
    setbuf(stdout, NULL);
    test = argc == 2 && !strcmp(argv[1], "--test");
    owner = pthread_self();
    wake = eventfd(0, EFD_NONBLOCK);
    if (wake < 0)
        return 1;
    FlutterEngineAOTDataSource source = {
        .type = kFlutterEngineAOTDataSourceTypeElfPath, .elf_path = "./app.so"};
    FlutterEngineAOTData aot;
    if (FlutterEngineCreateAOTData(&source, &aot) != kSuccess)
        return 2;
    FlutterTaskRunnerDescription runner = {
        .struct_size = sizeof(runner),
        .identifier = 1,
        .runs_task_on_current_thread_callback = on_main,
        .post_task_callback = post};
    FlutterCustomTaskRunners runners = {.struct_size = sizeof(runners),
                                        .platform_task_runner = &runner,
                                        .ui_task_runner = &runner,
                                        .render_task_runner = &runner};
    FlutterCompositor compositor = {
        .struct_size = sizeof(compositor),
        .create_backing_store_callback = allocate_gray,
        .collect_backing_store_callback = collect_gray,
        .present_view_callback = present_gray};
    FlutterProjectArgs args = {.struct_size = sizeof(args),
                               .assets_path = "./assets",
                               .compositor =
                                   getenv("FLUTTER_RGBA") ? NULL : &compositor,
                               .icu_data_path = "./icudtl.dat",
                               .aot_data = aot,
                               .custom_task_runners = &runners,
                               .platform_message_callback = message,
                               .vsync_callback = request_frame,
                               .shutdown_dart_vm_when_done = true};
    FlutterRendererConfig config = {.type = kSoftware};
    config.software.struct_size = sizeof(config.software);
    config.software.surface_present_callback = present;
    pixels = test ? calloc(1, sizeof(saved)) : ink_start();
    if (!pixels)
        return 3;
    memcpy(saved, pixels, sizeof(saved));
    if (test) {
        memset(pixels, 255, sizeof(saved));
        memset(shadow, 255, sizeof(shadow));
    }
    dispatch_ns = FlutterEngineGetCurrentTime();
    puts("Starting Flutter");
    if (FlutterEngineRun(FLUTTER_ENGINE_VERSION, &config, &args, NULL,
                         &engine) != kSuccess) {
        ink_close();
        return 4;
    }
    FlutterWindowMetricsEvent metrics = {.struct_size = sizeof(metrics),
                                         .width = WIDTH,
                                         .height = HEIGHT,
                                         .pixel_ratio = 1};
    if (FlutterEngineSendWindowMetricsEvent(engine, &metrics) == kSuccess)
        loop();
    else
        failed = true;
    FlutterEngineShutdown(engine);
    FlutterEngineCollectAOTData(aot);
    if (!test) {
        memcpy(pixels, saved, sizeof(saved));
        if (ink_refresh(0, 0, WIDTH, HEIGHT) < 0)
            failed = true;
        ink_close();
    }
    printf("Finished: %d changed frames\n", frames);
    return failed || !frames;
}
