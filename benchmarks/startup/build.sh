#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
sh experiments/flutter_counter/build.sh
out="$PWD/build/startup"
pkg="$out/package/flutter-startup"
mkdir -p "$pkg" "$out/package/documents"
cp build/flutter-counter/libflutter_engine.so "$out/"
cp build/flutter-counter/package/flutter-counter/*.gz "$pkg/"
cp build/FBInk/LICENSE "$pkg/FBInk-LICENSE"
cp build/flutter-counter/Roboto_LICENSE.txt "$pkg/"
cp benchmarks/startup/*.awk "$pkg/"
cp benchmarks/startup/StartupBench.sh "$out/package/documents/"
xz -6c "$out/libflutter_engine.so" > "$pkg/libflutter_engine.so.xz"
docker build -q -t kindle-startup-cross benchmarks/startup
docker run --rm --network none -v "$PWD:/repo:ro" -v "$out:/out" -w /out kindle-startup-cross sh -ec '
cc=arm-linux-gnueabihf-gcc
fb=/repo/build/FBInk
pkg=package/flutter-startup
$cc -O2 -s /repo/benchmarks/start.c -o "$pkg/start"
cp /unxz /XZ-LICENSE "$pkg/"
ulimit -c 0
$cc -O3 -mfpu=neon -DSTARTUP_BENCH -I/repo/benchmarks -I/repo/build/flutter-probe -I$fb \
 -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW \
 /repo/experiments/flutter_counter/runner.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -L. -lflutter_engine -pthread -lm -o counter
armrun() { qemu-arm -L /usr/arm-linux-gnueabihf "$@"; }
armrun "$pkg/unxz" < "$pkg/libflutter_engine.so.xz" > decoded
cmp decoded libflutter_engine.so
gzip -dc "$pkg/libflutter_engine.so.gz" > decoded
cmp decoded libflutter_engine.so
mkdir -p assets
for f in app.so icudtl.dat assets/FontManifest.json assets/Roboto-Regular.ttf; do
 gzip -dc "$pkg/${f##*/}.gz" > "$f"
done
armrun "$pkg/start" --clock
timeout 30 qemu-arm -L /usr/arm-linux-gnueabihf -E LD_LIBRARY_PATH=. -E BENCH_DRY=1 ./counter >run.log
cat run.log
grep -q "^Finished: 1 changed frames" run.log
gzip -nc counter > "$pkg/counter.gz"
'
cd "$out/package"
zip -q -FS ../../StartupBench.zip documents/StartupBench.sh flutter-startup/*
