#!/bin/sh
# Called from the project root. Reuse the benchmark's pinned Kindle HF libraries.
set -eu
out=$1
archive=build/three/ko.zip
mkdir -p build/three "$out/assets" "$out/libs" "$out/headers"
if [ ! -f "$archive" ]; then
    curl -fsSL https://github.com/koreader/koreader/releases/download/v2026.07.1/koreader-kindlehf-v2026.07.1.zip -o "$archive"
fi
echo "3343a916d12f36c01b59df1f65bd83ff5616e6c2a4dfbe919e7fa1400b8b1bbb  $archive" | shasum -a 256 -c -
unzip -jo "$archive" koreader/libs/libfreetype.so.6 koreader/libs/libz.so.1 koreader/libs/libturbojpeg.so.0.5.0 -d "$out/libs"
cp packages/ink_ui/native/assets/Roboto* "$out/assets/"
headers=${FT_HEADERS:-/opt/homebrew/include/freetype2}
if [ ! -f "$headers/ft2build.h" ]; then
    echo 'Set FT_HEADERS to the FreeType include directory containing ft2build.h' >&2
    exit 1
fi
cp -RL "$headers/." "$out/headers/"
cp packages/ink_ui/native/assets/jpeg/LICENSE.md "$out/libs/TurboJPEG-LICENSE.md"
cp packages/ink_ui/native/assets/jpeg/README.ijg "$out/libs/README.ijg"
printf '%s\n' 'Uses libjpeg-turbo. This software is based in part on the work of the Independent JPEG Group.' 'Uses FreeType (https://freetype.org) and zlib (https://zlib.net).' \
    'Kindle HF libraries from https://github.com/koreader/koreader/releases/tag/v2026.07.1' > "$out/libs/NOTICE.txt"
