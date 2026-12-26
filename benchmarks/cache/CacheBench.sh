#!/bin/sh
# Name: Flutter Cache Benchmark
# DontUseFBInk

set -eu
src=/mnt/us/flutter-cache
cd "$src"
ulimit -c 0
umask 077
exec >"result-$(date +%Y%m%d-%H%M%S).txt" 2>&1
work=$(mktemp -d /tmp/flutter-cache.XXXXXX)
trap 'rc=$?; echo "Exit code: $rc"; cd "$src"; rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
. "$src/engine.sh"
read -r engine_key engine_size < engine.txt
case "$engine_key" in ''|*[!0-9a-f]*) exit 1;; esac
[ "${#engine_key}" -eq 64 ] && [ "$engine_size" -gt 0 ] || exit 1
cp start "$work/"
cd "$work"
mkdir cache
chmod 700 start
unset BENCH_DRY FLUTTER_RGBA
uname -smr
df -k /tmp
echo "Engine $engine_key bytes=$engine_size"
round=0
# Alternate the gzip baseline before/after a cold + warm pair. Avoid
# retaining two engines at once on the Paperwhite's 64 MiB tmpfs.
for mode in gzip cold warm cold warm gzip cold warm gzip gzip cold warm; do
    round=$((round+1))
    echo "Run $round $mode"
    mkdir "run$round"
    cd "run$round"
    begin=$(../start --clock)
    mkdir assets
    for file in counter app.so icudtl.dat assets/FontManifest.json assets/Roboto-Regular.ttf; do
        gzip -dc "$src/${file##*/}.gz" > "$file"
    done
    before=$(../start --clock)
    prepare_engine "$mode"
    after=$(../start --clock)
    chmod 700 counter app.so
    export BEGIN_US=$begin BEFORE_US=$before AFTER_US=$after
    rc=0
    LD_LIBRARY_PATH="$PWD${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ../start ./counter >run.log 2>&1 || rc=$?
    cat run.log
    if [ "$rc" -ne 0 ]; then exit "$rc"; fi
    grep -q '^Frame 1: 0,0 1272x1696 ' run.log
    awk -v codec="$mode" -v round="$round" -f "$src/sample.awk" run.log >sample
    cat sample
    cat sample >>../samples
    cd ..
    rm -rf "run$round"
    if [ "$mode" = warm ]; then rm -f "cache/$engine_key"; fi
    sleep 1
done
awk -f "$src/compare.awk" samples
echo 'PASS: twelve launches'
