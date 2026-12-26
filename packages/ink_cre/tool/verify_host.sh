#!/bin/sh
set -eu
out="$PWD/build/ink_cre"
sh packages/ink_cre/native/build.sh host
dest=$(mktemp -d "$out/host/run.XXXXXX")
for settings in '480 610 22' '360 610 30' '480 610 22'; do
    dart run packages/ink_cre/example/read.dart "$out/host/libink_cre.dylib" \
        "$out/Roboto-Regular.ttf" "$out/book.epub" "$dest" $settings journal
done
for pass in 1 2; do
    dart run packages/ink_cre/example/features.dart "$out/host/libink_cre.dylib" "$out" "$dest"
done
if [ "${INK_CRE_TEST:-ON}" = OFF ]; then
    if nm -gU "$out/host/libink_cre.dylib" | grep cre_test_; then exit 1; fi
    exit 0
fi
dart run packages/ink_cre/tool/check.dart "$out/host/libink_cre.dylib" \
    "$out/Roboto-Regular.ttf" "$out/book.epub" "$dest"
