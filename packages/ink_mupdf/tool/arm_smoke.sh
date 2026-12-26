#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
pkg=packages/ink_mupdf
out="$PWD/build/ink_mupdf"
sh "$pkg/tool/build.sh" arm
stage=$(mktemp -d "$out/arm/stage.XXXXXX")
dart compile exe --target-os=linux --target-arch=arm "$pkg/tool/smoke.dart" -o "$stage/smoke"
dart compile exe --target-os=linux --target-arch=arm "$pkg/example/features.dart" -o "$stage/features"
cp "$out/arm/libink_mupdf.so" "$out/Ink sample.pdf" "$out/other.txt" "$out/features.pdf" \
    "$out/optional-missing-all.pdf" "$stage/"
wc -c "$stage/smoke" "$stage/features" "$stage/libink_mupdf.so"
docker run --rm --network none -v "$stage:/work" -e INK_MUPDF_TEST="${INK_MUPDF_TEST:-ON}" \
    ink-mupdf-cross sh -ec '
    mkdir lib
    sys=/usr/arm-linux-gnueabihf/lib
    loader=ld-linux-armhf.so.3
    cp -L "$sys/$loader" lib/
    arm-linux-gnueabihf-nm -D --defined-only libink_mupdf.so > exports
    if [ "$INK_MUPDF_TEST" = OFF ]; then
        if grep ink_pdf_test_ exports; then exit 1; fi
    else
        grep -q ink_pdf_test_count exports
    fi
    for file in smoke features libink_mupdf.so; do
        arm-linux-gnueabihf-readelf -h "$file" | grep "hard-float ABI"
        qemu-arm "$sys/$loader" --inhibit-cache --library-path "$sys" --list "./$file" > "$file.deps"
        while read -r name arrow path rest; do
            if [ "$arrow" = "=>" ]; then cp -L "$path" lib/; fi
        done < "$file.deps"
    done'
du -sh "$stage"
docker run --rm --network none -v "$stage:/work:ro" ink-mupdf-cross sh -ec '
    loader=/work/lib/ld-linux-armhf.so.3
    for file in smoke features libink_mupdf.so; do
        qemu-arm "$loader" --inhibit-cache --library-path /work/lib --list "./$file" > "/tmp/$file.deps"
        if grep "=>" "/tmp/$file.deps" | grep -v "=> /work/lib/"; then exit 1; fi
    done
    qemu-arm -L /work -E LD_LIBRARY_PATH=/work/lib ./smoke
    for pass in 1 2; do
        qemu-arm -L /work -E LD_LIBRARY_PATH=/work/lib ./features /work/libink_mupdf.so /work /tmp 20
    done'
