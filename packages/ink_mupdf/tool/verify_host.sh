#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
pkg=packages/ink_mupdf
out="$PWD/build/ink_mupdf"
sh "$pkg/tool/build.sh" mac
library="$out/mac/libink_mupdf.dylib"
dest=$(mktemp -d "$out/mac/run.XXXXXX")
wc -c "$library"
nm -gU "$library" >"$dest/exports"
if [ "${INK_MUPDF_TEST:-ON}" = OFF ]; then
    if grep ink_pdf_test_ "$dest/exports"; then exit 1; fi
else
    grep -q ink_pdf_test_count "$dest/exports"
fi
for pass in 1 2; do
    dart run "$pkg/example/features.dart" "$library" "$out" "$dest" 100
done
