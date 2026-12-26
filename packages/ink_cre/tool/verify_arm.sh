#!/bin/sh
set -eu
out="$PWD/build/ink_cre"
native="$PWD/packages/ink_cre/native"
sh "$native/build.sh" arm
dart compile exe --target-os=linux --target-arch=arm packages/ink_cre/example/read.dart -o "$out/arm/read"
dart compile exe --target-os=linux --target-arch=arm packages/ink_cre/example/features.dart -o "$out/arm/features"
set -- read features
if [ "${INK_CRE_TEST:-ON}" = ON ]; then
    dart compile exe --target-os=linux --target-arch=arm packages/ink_cre/tool/check.dart -o "$out/arm/check"
    set -- "$@" check
fi
stage=$(mktemp -d "$out/arm/stage.XXXXXX")
docker run --rm --network none -v "$native:/native:ro" -v "$out:/out" ink-cre-arm sh /native/stage.sh "${stage##*/}" "$@"
du -sh "$stage"
docker run --rm --network none -v "$stage:/stage:ro" -v "$out/arm:/results" \
    -w /tmp ink-cre-arm sh -ec '
    dest=$(mktemp -d /results/run.XXXXXX)
    set -- read features libink_cre.so
    if [ -f /stage/check ]; then
        set -- "$@" check
    elif arm-linux-gnueabihf-nm -D /stage/libink_cre.so | grep cre_test_; then
        exit 1
    fi
    for file in "$@"; do
        qemu-arm /stage/lib/ld-linux-armhf.so.3 --inhibit-cache --library-path /stage/lib \
            --list "/stage/$file" > "$dest/$file.deps"
        if grep "=>" "$dest/$file.deps" | grep -v "=> /stage/lib/"; then
            echo "Unstaged ARM dependency" >&2
            exit 1
        fi
    done
    for settings in "480 610 22" "360 610 30" "480 610 22"; do
        qemu-arm -L /stage -E LD_LIBRARY_PATH=/stage/lib /stage/read /stage/libink_cre.so \
            /stage/Roboto-Regular.ttf /stage/book.epub "$dest" $settings journal
    done
    for pass in 1 2; do
        qemu-arm -L /stage -E LD_LIBRARY_PATH=/stage/lib /stage/features /stage/libink_cre.so /stage "$dest"
    done
    if [ ! -f /stage/check ]; then exit 0; fi
    qemu-arm -L /stage -E LD_LIBRARY_PATH=/stage/lib /stage/check /stage/libink_cre.so \
        /stage/Roboto-Regular.ttf /stage/book.epub "$dest"'
