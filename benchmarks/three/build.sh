#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
out=$PWD/build/three
pkg=$out/package/three-way
stage=$out/stage
mkdir -p "$pkg" "$out/package/documents" "$stage/assets"
if [ ! -f "$out/ko.zip" ]; then
    curl -fsSL https://github.com/koreader/koreader/releases/download/v2026.07.1/koreader-kindlehf-v2026.07.1.zip -o "$out/ko.zip"
fi
echo '3343a916d12f36c01b59df1f65bd83ff5616e6c2a4dfbe919e7fa1400b8b1bbb  build/three/ko.zip' | shasum -a 256 -c -
(cd "$out" && unzip -qo ko.zip 'koreader/*')
(cd "$out/koreader" && tar cf - luajit setupkoenv.lua git-rev common/dkjson.lua \
 ffi/loadlib.lua ffi/freetype.lua ffi/freetype_h.lua ffi/blitbuffer.lua ffi/posix.lua ffi/posix_h.lua ffi/util.lua \
 libs/libblitbuffer.so libs/libkoreader-lfs.so libs/libfreetype.so.6 libs/libz.so.1) | (cd "$stage" && tar xf -)
cp benchmarks/three/*.lua "$stage/"
cp build/reader/assets/* "$stage/assets/"
cp build/reader/book.json build/reader/libflutter_engine.so build/reader/icudtl.dat "$stage/"
cp build/flutter-counter/app.so "$stage/counter.so"
cp build/reader/app.so "$stage/reader.so"
cp build/counter-phase1/ink "$stage/ink-counter"
cp build/reader/ink "$stage/ink-reader"
cp "$out/koreader/COPYING" "$pkg/KOReader-COPYING"
cp build/FBInk/LICENSE "$pkg/FBInk-LICENSE"
cp build/reader/Roboto_LICENSE.txt "$pkg/"
cp benchmarks/check.awk "$pkg/counter.awk"
cp benchmarks/reader/check.awk "$pkg/reader.awk"
docker run --rm --network none -v "$PWD:/repo:ro" -v "$stage:/out" -w /out flutter-probe-cross sh -ec '
cc=arm-linux-gnueabihf-gcc
fb=/repo/build/FBInk
flags="-O2 -I/repo/benchmarks -I/repo/build/flutter-probe -I$fb -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW"
$cc -O2 /repo/benchmarks/start.c -o start
for kind in counter reader; do
  if [ "$kind" = reader ]; then flags="$flags -DREADER"; fi
  $cc $flags -shared -fPIC -Wl,-z,defs /repo/benchmarks/counter.c /repo/benchmarks/reader/font.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -lm -o "$kind-bridge.so"
  $cc $flags -O3 -mfpu=neon /repo/experiments/flutter_counter/runner.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -L. -lflutter_engine -pthread -lm -o "flutter-$kind"
done
'
sh benchmarks/three/test.sh
cp benchmarks/three/ThreeWay.sh "$out/package/documents/"
cp benchmarks/three/compare.awk "$pkg/"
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
zip -q -FS ../../ThreeWay.zip documents/ThreeWay.sh three-way/*
