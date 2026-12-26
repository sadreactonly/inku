#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
sh experiments/flutter_counter/prepare_engine.sh build/flutter-counter
docker run --rm --network none -v "$PWD/experiments/flutter_counter:/src:ro" -v "$PWD/packages/ink_ui/native:/native:ro" \
 -v "$PWD/build/FBInk:/fb:ro" -v "$PWD/build/flutter-probe:/probe:ro" -v "$PWD/build/flutter-counter:/out" -w /out flutter-probe-cross sh -ec '
arm-linux-gnueabihf-gcc -O3 -mfpu=neon -Wall -I/probe -I/native -I/fb -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW \
 /src/runner.c /fb/fbink.c /fb/cutef8/utf8.c /fb/cutef8/dfa.c -L. -lflutter_engine -pthread -lm -o counter
ulimit -c 0
timeout 90 qemu-arm -L /usr/arm-linux-gnueabihf -E LD_LIBRARY_PATH=. ./counter --test >test.log
cat test.log
grep -q "^Frame 1: 0,0 1272x1696 " test.log
for frame in frame[0-4].pgm; do cp "$frame" "gray-$frame"; done
timeout 90 qemu-arm -L /usr/arm-linux-gnueabihf -E LD_LIBRARY_PATH=. -E FLUTTER_RGBA=1 ./counter --test >test.log
cat test.log
grep -q "^Frame 1: 0,0 1272x1696 " test.log
for frame in frame[0-4].pgm; do cmp "$frame" "gray-$frame"; done
cmp frame0.pgm frame2.pgm
cmp frame0.pgm frame4.pgm
'
