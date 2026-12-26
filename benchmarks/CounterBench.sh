#!/bin/sh
# Name: Counter Phase 1
# DontUseFBInk

set -eu
src=/mnt/us/counter-phase1
cd "$src"
ulimit -c 0
work=$(mktemp -d /tmp/counter-phase1.XXXXXX)
log="$src/result-$(date +%Y%m%d-%H%M%S).txt"
exec >"$log" 2>&1
trap 'rc=$?; echo "Exit code: $rc"; cd "$src"; rm -rf "$work"' EXIT
uname -smr
df -k /tmp
mkdir "$work/assets"
for file in start ink previous flutter libink.so libflutter_engine.so app.so icudtl.dat assets/FontManifest.json assets/Roboto-Regular.ttf; do
    gzip -dc "${file##*/}.gz" > "$work/$file"
done
cd "$work"
chmod 700 start ink previous flutter libink.so libflutter_engine.so app.so
unset BENCH_DRY
round=0
# Each implementation runs once per position within a block of three.
unset FLUTTER_RGBA
for app in ink previous flutter previous flutter ink flutter ink previous; do
    variant=$app
    round=$((round+1))
    echo "Run $round $variant"
    rc=0
    LD_LIBRARY_PATH="$work${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ./start "./$app" >run.log 2>&1 || rc=$?
    cat run.log
    if [ "$rc" -ne 0 ]; then exit "$rc"; fi
    awk -f "$src/check.awk" run.log
    sleep 1
done
echo "PASS: nine complete runs"
