#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
out="$PWD/build/counter-phase1"
mkdir -p "$out/package/documents" "$out/package/counter-phase1"
# Reuse the exact binaries from the previous device run for paired comparisons.
base=build/counter-bench-opt
echo 'b4c66b93327d763bdf4b76be4ac168f7c04cc26cfa224b948e7a9c59bded9281  build/counter-bench-opt/flutter' | shasum -a 256 -c -
cp "$base/flutter" "$out/previous"
for file in ink libink.so start app.so icudtl.dat; do
    cp "$base/$file" "$out/"
done
sh experiments/flutter_counter/prepare_engine.sh "$out"
cp -R "$base/assets" "$out/"
docker run --rm --network none -v "$PWD:/repo:ro" -v "$out:/out" -w /out flutter-probe-cross sh -ec '
cc=arm-linux-gnueabihf-gcc
fb=/repo/build/FBInk
flags="-O2 -I/repo/benchmarks -I/repo/build/flutter-probe -I$fb -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW"
$cc $flags -O3 -mfpu=neon /repo/experiments/flutter_counter/runner.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -L. -lflutter_engine -pthread -lm -o flutter
ulimit -c 0
for variant in ink previous flutter; do
  timeout 90 qemu-arm -L /usr/arm-linux-gnueabihf -E LD_LIBRARY_PATH=. -E BENCH_DRY=1 ./$variant > "$variant.log"
  cat "$variant.log"
  awk -f /repo/benchmarks/check.awk "$variant.log"
done'
cp benchmarks/CounterBench.sh "$out/package/documents/CounterPhase1.sh"
cp benchmarks/check.awk "$out/package/counter-phase1/"
cp build/FBInk/LICENSE "$out/package/counter-phase1/FBInk-LICENSE"
cd "$out"
for file in start ink previous flutter libink.so libflutter_engine.so app.so icudtl.dat assets/Roboto-Regular.ttf assets/FontManifest.json; do
 gzip -nc "$file" > "package/counter-phase1/${file##*/}.gz"
done
cd package
zip -q -FS ../../CounterPhase1.zip documents/CounterPhase1.sh counter-phase1/*
