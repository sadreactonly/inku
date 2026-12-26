#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
out=$PWD/build/quick-native
pkg=$out/package/quick-native
stage=$out/stage
mkdir -p "$pkg" "$out/package/documents" "$stage/assets"
cp -R build/quick/stage/. "$stage/"
dart compile exe --target-os=linux --target-arch=arm packages/ink_ui/example/counter.dart -o "$stage/ink-native-counter"
dart compile exe --target-os=linux --target-arch=arm benchmarks/reader/ink.dart -o "$stage/ink-native-reader"
cp build/three/package/three-way/*LICENSE* build/three/package/three-way/KOReader-COPYING "$pkg/"
cp benchmarks/check.awk "$pkg/counter.awk"
cp benchmarks/quick/reader.awk "$pkg/reader.awk"
mkdir -p "$out/headers"
cp -RL "${FT_HEADERS:-/opt/homebrew/include/freetype2}/." "$out/headers/"
docker run -v "$out/headers:/ft:ro" --rm --network none -v "$PWD:/repo:ro" -v "$stage:/out" -w /out flutter-probe-cross sh -ec '
cc=arm-linux-gnueabihf-gcc
fb=/repo/build/FBInk
flags="-DQUICK_BENCH -O2 -I/repo/benchmarks -I/repo/build/flutter-probe -I$fb -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW"
for kind in counter reader; do
  if [ "$kind" = reader ]; then flags="$flags -DREADER"; fi
  $cc $flags -O3 -mfpu=neon -I/ft -shared -fPIC -Wl,-z,defs /repo/benchmarks/counter.c /repo/packages/ink_ui/native/freetype.c /repo/packages/ink_ui/native/composite.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -Llibs -Wl,-rpath-link,/out/libs -l:libfreetype.so.6 -l:libz.so.1 -lm -o "$kind-native.so"
done
'

cp benchmarks/quick_native/QuickNative.sh "$out/package/documents/"
cp benchmarks/quick_native/compare.awk "$pkg/"
cp benchmarks/quick_native/regression.awk "$pkg/"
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
zip -q -FS ../../QuickNative.zip documents/QuickNative.sh quick-native/*
