FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc-arm-linux-gnueabihf libc6-dev-armhf-cross qemu-user
WORKDIR /fbink
COPY display.c input_wait.h counter.c typeface.c freetype.c composite.c /
ENV INK_SOURCE=display.c
CMD backend=/typeface.c; \
    if [ "$INK_RENDERER" = native ]; then \
        backend="-O3 -DINK_LINE_PLAN -mfpu=neon -I/out/headers /freetype.c /composite.c -L/out/libs -Wl,-rpath-link,/out/libs -l:libfreetype.so.6 -l:libz.so.1"; \
    fi; \
    arm-linux-gnueabihf-gcc -pthread -O2 -shared -fPIC -Wl,-z,defs -I. \
    -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW \
    fbink.c cutef8/utf8.c cutef8/dfa.c "/$INK_SOURCE" $backend -lm -o /out/libink.so
