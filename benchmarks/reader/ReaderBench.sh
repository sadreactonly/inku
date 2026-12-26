#!/bin/sh
# Name: Reader Benchmark
# DontUseFBInk

set -eu
src=/mnt/us/reader-bench
cd "$src"
ulimit -c 0
work=$(mktemp -d /tmp/reader-bench.XXXXXX)
log="$src/result-$(date +%Y%m%d-%H%M%S).txt"
exec >"$log" 2>&1
trap 'rc=$?; echo "Exit code: $rc"; cd "$src"; rm -rf "$work"' EXIT
uname -smr
df -k /tmp
mkdir "$work/assets"
for file in start ink flutter libink.so libflutter_engine.so app.so icudtl.dat assets/FontManifest.json assets/Roboto-Regular.ttf book.json; do
    gzip -dc "${file##*/}.gz" > "$work/$file"
done
cd "$work"
chmod 700 start ink flutter libink.so libflutter_engine.so app.so
unset BENCH_DRY
round=0
unset FLUTTER_RGBA
for app in ink flutter flutter ink; do
    variant=$app
    round=$((round+1))
    echo "Run $round $variant" >>all.log; echo "Run $round $variant"
    rc=0
    LD_LIBRARY_PATH="$work${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ./start "./$app" >run.log 2>&1 || rc=$?
    cat run.log
    if [ "$rc" -ne 0 ]; then exit "$rc"; fi
    awk -f "$src/check.awk" run.log >summary.txt
    cat summary.txt
    cat run.log summary.txt >>all.log
    sleep 1
done
awk -f "$src/compare.awk" all.log
echo "PASS: four complete runs"
