#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
echo 'ef00bf383c5d5336779dc5e388adc4448bd8127d77f31c70844d335ba9651924  build/JpegPressure.zip' | shasum -a 256 -c -
out=$PWD/build/memory-pressure
mkdir -p "$out"
work=$(mktemp -d "$out/build.XXXXXX")
trap 'rm -rf "$work"' EXIT
unzip -q build/JpegPressure.zip -d "$work"
mv "$work/jpeg-pressure" "$work/memory-pressure"
pkg=$work/memory-pressure
mv "$pkg/ink.gz" "$pkg/baseline.gz"
mkdir "$work/headers" "$work/libs"
cp -RL "${FT_HEADERS:-/opt/homebrew/include/freetype2}/." "$work/headers/"
for file in libfreetype.so.6 libz.so.1; do
    gzip -dc "$pkg/libs_$file.gz" > "$work/libs/$file"
done
docker run --rm --network none -v "$PWD:/repo:ro" -v "$work:/out" -w /out flutter-probe-cross sh -ec '
fb=/repo/build/FBInk
native=/repo/packages/ink_ui/native
arm-linux-gnueabihf-gcc -DPRESSURE_BENCH -DSHELF_BENCH -DQUICK_BENCH -DREADER -I/repo/benchmarks -I/repo/build/flutter-probe -I$fb -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW -O3 -mfpu=neon -pthread -DINK_LINE_PLAN -Iheaders -shared -fPIC -Wl,-z,defs /repo/benchmarks/quick_latest/poll.c $native/freetype.c $native/composite.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -Llibs -Wl,-rpath-link,/out/libs -l:libfreetype.so.6 -l:libz.so.1 -lm -o optimized.so
'
gzip -nc "$work/optimized.so" > "$pkg/optimized.so.gz"
echo 'optimized.so.gz optimized.so' >> "$pkg/files.txt"
dart compile exe -DINK_BRIDGE=./optimized.so -DEPUB_BENCH=true -DNATIVE_JPEG_BENCH=true -DMEMORY_PRESSURE=true --target-os=linux --target-arch=arm benchmarks/pressure/ink.dart -o "$work/ink"
gzip -nc "$work/ink" > "$pkg/ink.gz"
cd "$work"
sed -e 's/jpeg-pressure/memory-pressure/g' -e 's/Name: JPEG Pressure Benchmark/Name: Memory Pressure Benchmark/' \
    -e '/grep -q "\^JPEG: libjpeg-turbo"/a\
        grep -q "^decoded_buffers_reused=270$" run.log
' -e '/^awk .*summary /,$d' documents/JpegPressure.sh > documents/MemoryPressure.sh
grep -q 'decoded_buffers_reused=270' documents/MemoryPressure.sh
cat >> documents/MemoryPressure.sh <<'END'
awk '/^summary /{
    split($4,c,"=");split($5,w,"=");split($6,r,"=");split($7,m,"=")
    cold[$2]=c[2];warm[$2]=w[2];again[$2]=r[2];ram[$2]=m[2]
} END{
    split("baseline ink flutter lua",names," ")
    for(i=1;i<=4;i++){
        a=names[i]
        if(cold[a]<=0 || warm[a]<=0 || again[a]<=0 || ram[a]<=0)exit 1
    }
    for(i=1;i<=4;i++){
        a=names[i]
        if(a!="ink")printf "optimized vs %s peak_delta_mib=%+.2f cold_ratio=%.3f warm_ratio=%.3f return_ratio=%.3f\n",a,ram["ink"]-ram[a],cold["ink"]/cold[a],warm["ink"]/warm[a],again["ink"]/again[a]
    }
}' totals
echo 'PASS: 4 launches, 144 page turns, 252 distinct JPEGs'
END
zip -q -FS "$out/../MemoryPressure.zip" documents/MemoryPressure.sh memory-pressure/*
