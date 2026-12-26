#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
out="$PWD/build/reader"
mkdir -p "$out/package/documents" "$out/package/reader-bench"
if [ ! -f "$out/alice.txt" ]; then
 curl -fsSL https://www.gutenberg.org/cache/epub/11/pg11.txt -o "$out/alice.txt"
fi
echo '01b38ea4c710a84bc18d0bd41271a5a1a92b94e97b2812f4dece97d4a694725e  build/reader/alice.txt' | shasum -a 256 -c -
sh experiments/flutter_counter/compile.sh reader
clang -O2 -DPAGINATE -Ibuild/FBInk benchmarks/reader/font.c -o "$out/metrics"
(cd "$out" && python3 ../../benchmarks/reader/paginate.py)
dart compile exe --target-os=linux --target-arch=arm benchmarks/reader/ink.dart -o "$out/ink"
sh experiments/flutter_counter/prepare_engine.sh "$out"
docker run --rm --network none -v "$PWD:/repo:ro" -v "$out:/out" -w /out flutter-probe-cross sh -ec '
cc=arm-linux-gnueabihf-gcc
fb=/repo/build/FBInk
flags="-O2 -DREADER -I/repo/benchmarks -I/repo/build/flutter-probe -I$fb -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW"
$cc -O2 /repo/benchmarks/start.c -o start
$cc $flags -shared -fPIC -Wl,-z,defs /repo/benchmarks/counter.c /repo/benchmarks/reader/font.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -lm -o libink.so
$cc $flags -O3 -mfpu=neon /repo/experiments/flutter_counter/runner.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -L. -lflutter_engine -pthread -lm -o flutter
ulimit -c 0
for app in ink flutter; do
  mkdir -p "$app-frames"
  timeout 180 qemu-arm -L /usr/arm-linux-gnueabihf -E LD_LIBRARY_PATH=. -E BENCH_DRY=1 ./$app > "$app.log"
  awk -f /repo/benchmarks/reader/check.awk "$app.log"
  for n in 100 102 104 106; do cmp page0.pgm page$n.pgm; done
  for n in 1 101 103 105 107; do if cmp -s page0.pgm page$n.pgm; then exit 1; fi; done
  mv page*.pgm "$app-frames/"
done'
cp benchmarks/reader/ReaderBench.sh "$out/package/documents/"
cp benchmarks/reader/compare.awk benchmarks/reader/check.awk "$out/Roboto_LICENSE.txt" "$out/package/reader-bench/"
cp build/FBInk/LICENSE "$out/package/reader-bench/FBInk-LICENSE"
cd "$out"
for file in start ink flutter libink.so libflutter_engine.so app.so icudtl.dat assets/Roboto-Regular.ttf assets/FontManifest.json book.json; do
 gzip -nc "$file" > "package/reader-bench/${file##*/}.gz"
done
cd package
zip -q -FS ../../ReaderBench.zip documents/ReaderBench.sh reader-bench/*
