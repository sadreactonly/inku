#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
out=$PWD/build/quick
pkg=$out/package/quick-bench
stage=$out/stage
mkdir -p "$pkg" "$out/package/documents" "$stage/assets"
cp -R build/three/stage/. "$stage/"
cp build/flutter-counter/app.so "$stage/counter.so"
cp build/reader/app.so "$stage/reader.so"
cp build/three/package/three-way/*LICENSE* build/three/package/three-way/KOReader-COPYING "$pkg/"
cp benchmarks/check.awk "$pkg/counter.awk"
cp benchmarks/quick/reader.awk "$pkg/reader.awk"
mkdir -p "$out/headers"
cp -RL "${FT_HEADERS:-/opt/homebrew/include/freetype2}/." "$out/headers/"
docker run -v "$out/headers:/ft:ro" --rm --network none -v "$PWD:/repo:ro" -v "$stage:/out" -w /out flutter-probe-cross sh -ec '
cc=arm-linux-gnueabihf-gcc
fb=/repo/build/FBInk
flags="-DQUICK_BENCH -O2 -I/repo/benchmarks -I/repo/build/flutter-probe -I$fb -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW"
$cc -O2 /repo/benchmarks/start.c -o start
for kind in counter reader; do
  if [ "$kind" = reader ]; then flags="$flags -DREADER"; fi
  $cc $flags -shared -fPIC -Wl,-z,defs /repo/benchmarks/counter.c /repo/benchmarks/reader/font.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -lm -o "$kind-bridge.so"
  $cc $flags -O3 -mfpu=neon -I/ft -shared -fPIC -Wl,-z,defs /repo/benchmarks/counter.c /repo/packages/ink_ui/native/freetype.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -Llibs -Wl,-rpath-link,/out/libs -l:libfreetype.so.6 -l:libz.so.1 -lm -o "$kind-ft.so"
  $cc $flags -O3 -mfpu=neon /repo/experiments/flutter_counter/runner.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -L. -lflutter_engine -pthread -lm -o "flutter-$kind"
done
'

cp benchmarks/quick/QuickBench.sh "$out/package/documents/"
cp benchmarks/quick/compare.awk "$pkg/"
cp benchmarks/three/*.lua "$pkg/"
echo 'KOReader v2026.07.1 Kindle HF https://github.com/koreader/koreader/releases/tag/v2026.07.1' > "$pkg/SOURCE.txt"
echo 'LuaJIT https://luajit.org/luajit.html' >> "$pkg/SOURCE.txt"
(cd "$stage" && find . -type f ! -name '._*' | LC_ALL=C sort) | while read -r file; do
    file=${file#./}
    archive=$(echo "$file" | tr / _).gz
    gzip -nc "$stage/$file" > "$pkg/$archive"
    echo "$archive $file"
done > "$pkg/files.txt"
cd "$out/package"
zip -q -FS ../../QuickBench.zip documents/QuickBench.sh quick-bench/*
