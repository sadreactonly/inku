#!/bin/sh
# Name: Flutter Startup Benchmark
# DontUseFBInk

set -eu
src=/mnt/us/flutter-startup
cd "$src"
ulimit -c 0
exec >"result-$(date +%Y%m%d-%H%M%S).txt" 2>&1
work=$(mktemp -d /tmp/flutter-startup.XXXXXX)
trap 'rc=$?; echo "Exit code: $rc"; cd "$src"; rm -rf "$work"' EXIT
cp start unxz "$work/"
cd "$work"
chmod 700 start unxz
unset BENCH_DRY FLUTTER_RGBA
uname -smr
df -k /tmp
round=0
# Balance which codec goes first. Every run gets freshly unpacked files.
for codec in gzip xz xz gzip gzip xz xz gzip; do
    round=$((round+1))
    echo "Run $round $codec"
    mkdir "run$round"
    cd "run$round"
    begin=$(../start --clock)
    mkdir assets
    for file in counter app.so icudtl.dat assets/FontManifest.json assets/Roboto-Regular.ttf; do
        gzip -dc "$src/${file##*/}.gz" > "$file"
    done
    before=$(../start --clock)
    if [ "$codec" = gzip ]; then
        gzip -dc "$src/libflutter_engine.so.gz" > libflutter_engine.so
    else
        ../unxz < "$src/libflutter_engine.so.xz" > libflutter_engine.so
    fi
    after=$(../start --clock)
    chmod 700 counter app.so libflutter_engine.so
    export BEGIN_US=$begin BEFORE_US=$before AFTER_US=$after
    rc=0
    LD_LIBRARY_PATH="$PWD${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ../start ./counter >run.log 2>&1 || rc=$?
    cat run.log
    if [ "$rc" -ne 0 ]; then exit "$rc"; fi
    awk -v codec="$codec" -v round="$round" -f "$src/sample.awk" run.log >sample
    cat sample
    cat sample >>../samples
    cd ..
    rm -rf "run$round"
    sleep 1
done
awk -f "$src/compare.awk" samples
echo 'PASS: eight launches'
