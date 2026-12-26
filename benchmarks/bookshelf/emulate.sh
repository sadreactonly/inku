#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
name=ShelfBench; folder=shelf-bench; out=bookshelf; runs=3
case ${1:-} in
 --memory) name=MemoryPressure; folder=memory-pressure; out=memory-pressure/frames; runs=4 ;;
 --jpeg) name=JpegPressure; folder=jpeg-pressure; out=jpeg-pressure/frames; runs=4 ;;
 --pressure) name=CoverPressure; folder=cover-pressure; out=pressure/frames; runs=4 ;;
 --epub) name=EpubShelf; folder=epub-shelf; out=epub-shelf/frames; runs=4 ;;
 '') ;;
 *) exit 2 ;;
esac
mkdir -p "$PWD/build/$out"
pkg=$(mktemp -d "$PWD/build/$out/check.XXXXXX")
trap 'rm -rf "$pkg"' EXIT
unzip -q "build/$name.zip" -d "$pkg"
docker run -e folder="$folder" -e name="$name" -e runs="$runs" -v "$PWD/build/$out:/results" --rm --network none --tmpfs /tmp:exec,size=120m -v "$pkg:/pkg:ro" flutter-probe-cross sh -ec '
mkdir -p /mnt/us
cp -R /pkg/$folder /mnt/us/
cd /mnt/us/$folder
sed -e "s/unset BENCH_DRY/export BENCH_DRY=1; unset/" \
    -e "s|\./start |timeout 180 qemu-arm -L /usr/arm-linux-gnueabihf |" /pkg/documents/$name.sh >/run.sh
cat >/check <<EOF
test "\$rc" = 0
if [ -f covers.bin ]; then
    cmp page0.pgm page36.pgm
    for pair in 26:28 27:29 26:30 27:31 26:32 25:33 24:34 23:35; do
        cmp page\${pair%:*}.pgm page\${pair#*:}.pgm
    done
    for n in 1 23 24 25 26 27; do
        if cmp -s page0.pgm page\$n.pgm; then exit 1; fi
    done
else
cmp page0.pgm page12.pgm
cmp page0.pgm page15.pgm
for n in 1 13 14; do
    if cmp -s page0.pgm page\$n.pgm; then exit 1; fi
done
if cmp -s page13.pgm page14.pgm; then exit 1; fi
fi
mkdir -p /results/\$app
mv page*.pgm /results/\$app/
EOF
sed -i "/cat run.log$/r /check" /run.sh
sh /run.sh || { tail -25 result-*.txt; exit 1; }
grep -E "^(summary |optimized vs |decoded_buffers_reused=|PASS|Exit code)" result-*.txt
grep -q "^PASS: $runs launches" result-*.txt
if [ "$runs" = 4 ]; then
    if [ "$name" != JpegPressure ]; then
        for f in /results/baseline/page*.pgm; do cmp "$f" "/results/ink/${f##*/}"; done
    fi
    grep "^thumbnails " result-*.txt
fi
'
if [ "$name" = JpegPressure ]; then
    python3 benchmarks/pressure/compare_frames.py "build/$out"
fi
