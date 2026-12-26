#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
docker run --rm --network none -v "$PWD/build/three/stage:/stage:ro" -v "$PWD/build/three:/results" -w /tmp flutter-probe-cross sh -ec '
ulimit -c 0
cp -R /stage/. .
for kind in counter reader; do
    ln -sf "$kind-bridge.so" libink.so
    ln -sf "$kind.so" app.so
    for app in lua ink flutter; do
        set -- "./$app-$kind"
        if [ "$app" = lua ]; then set -- ./luajit main.lua "$kind"; fi
        log=/results/$kind-$app.log
        timeout 180 qemu-arm -L /usr/arm-linux-gnueabihf -E LD_LIBRARY_PATH=.:./libs -E BENCH_DRY=1 "$@" >"$log" 2>&1 || { tail -20 "$log"; exit 1; }
        awk -f "/results/package/three-way/$kind.awk" "$log"
        if [ "$kind" = reader ]; then
            for n in 100 102 104 106; do cmp page0.pgm page$n.pgm; done
            for n in 1 101 103 105 107; do if cmp -s page0.pgm page$n.pgm; then exit 1; fi; done
            mkdir -p "/results/$app-pages"
            mv page*.pgm "/results/$app-pages/"
        elif [ "$app" = lua ]; then cp counter.pgm /results/; fi
    done
done'
