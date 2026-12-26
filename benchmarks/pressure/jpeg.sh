#!/bin/sh
# Preserve the exact previous optimized ink_ui app, engine, decoders and fixtures.
set -eu
cd "$(dirname "$0")/../.."
echo '6a34440df562fcc97c048025a8a615afa248948342157500580662d3c521a825  build/CoverPressure.zip' | shasum -a 256 -c -
out=$PWD/build/jpeg-pressure
mkdir -p "$out"
work=$(mktemp -d "$out/build.XXXXXX")
trap 'rm -rf "$work"' EXIT
unzip -q build/CoverPressure.zip -d "$work"
cd "$work"
mv cover-pressure jpeg-pressure
mv jpeg-pressure/ink.gz jpeg-pressure/baseline.gz
cd - >/dev/null
dart compile exe -DEPUB_BENCH=true -DNATIVE_JPEG_BENCH=true --target-os=linux --target-arch=arm benchmarks/pressure/ink.dart -o "$work/ink"
gzip -nc "$work/ink" > "$work/jpeg-pressure/ink.gz"
cp packages/ink_ui/native/assets/jpeg/* "$work/jpeg-pressure/"
echo 'This software is based in part on the work of the Independent JPEG Group.' >> "$work/jpeg-pressure/SOURCE.txt"
cd "$work"
sed -e 's/cover-pressure/jpeg-pressure/g' -e 's/Name: Cover Pressure Benchmark/Name: JPEG Pressure Benchmark/' \
    -e '/grep -Eq "\^thumbnails hits=45/i\
        grep -q "^JPEG: libjpeg-turbo" run.log
' documents/CoverPressure.sh > documents/JpegPressure.sh
grep -q 'JPEG: libjpeg-turbo' documents/JpegPressure.sh
zip -q -FS "$out/../JpegPressure.zip" documents/JpegPressure.sh jpeg-pressure/*
