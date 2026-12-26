#include <dlfcn.h>
#include <inttypes.h>
#include <stdio.h>
#include "embedder.h"

int main(void) {
    setbuf(stdout, NULL);
    puts("Loading ARM Flutter engine");
    void *engine = dlopen("./libflutter_engine.so", RTLD_NOW | RTLD_LOCAL);
    if (!engine) {
        fprintf(stderr, "dlopen failed: %s\n", dlerror());
        return 1;
    }
    puts("Engine loaded, checking embedder API");
    FlutterEngineResult (*get_api)(FlutterEngineProcTable *) =
        dlsym(engine, "FlutterEngineGetProcAddresses");
    if (!get_api) {
        fprintf(stderr, "API lookup failed: %s\n", dlerror());
        return 2;
    }
    FlutterEngineProcTable api = {.struct_size = sizeof(api)};
    if (get_api(&api) != kSuccess || !api.Initialize || !api.RunInitialized ||
        !api.CreateAOTData || !api.GetCurrentTime || !api.RunsAOTCompiledDartCode) {
        fputs("Incomplete Flutter embedder API\n", stderr);
        return 3;
    }
    uint64_t time = api.GetCurrentTime();
    bool aot = api.RunsAOTCompiledDartCode();
    printf("Flutter clock ns=%" PRIu64 " AOT=%d\n", time, aot);
    if (!time || !aot) return 4;
    puts("PASS: Flutter engine load and AOT API only");
    return 0;
}
