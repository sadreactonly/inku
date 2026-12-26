#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
pkg=$PWD/packages/ink_mupdf
out=$PWD/build/ink_mupdf
version=1.28.7
archive=mupdf-$version-source.tar.gz
hash=4052527c5064dc15033f8c2d842665afd409be520c9f52945ef703e5dec9d3ea
target=${1:-mac}
case "$target" in mac|arm) ;; *) echo 'Usage: build.sh [mac|arm]' >&2; exit 2;; esac
mkdir -p "$out/$target"
cd "$out"
if [ ! -f "$archive" ]; then
    curl -fLsS --retry 3 "https://casper.mupdf.com/downloads/archive/$archive" -o "$archive.part"
    printf '%s  %s\n' "$hash" "$archive.part" | shasum -a 256 -c -
    mv "$archive.part" "$archive"
fi
printf '%s  %s\n' "$hash" "$archive" | shasum -a 256 -c -
if [ ! -f "$target/source/.verified-$hash" ]; then
    mkdir -p "$target/source"
    tar -xzf "$archive" --strip-components=1 -C "$target/source"
    touch "$target/source/.verified-$hash"
fi
python3 "$pkg/tool/fixture.py"
python3 "$pkg/tool/features.py"
swift -module-cache-path "$out/swift-cache" "$pkg/tool/locked.swift" "$out/locked.pdf"
if [ "$target" = mac ]; then
    sh "$pkg/native/compile.sh" mac "$pkg/native"
else
    docker image inspect ink-mupdf-cross >/dev/null 2>&1 ||
        docker build -t ink-mupdf-cross "$pkg/native"
    docker run --rm --network none -e INK_MUPDF_TEST="${INK_MUPDF_TEST:-ON}" -v "$out:/work" -v "$pkg/native:/native:ro" \
        ink-mupdf-cross sh /native/compile.sh arm /native
fi
