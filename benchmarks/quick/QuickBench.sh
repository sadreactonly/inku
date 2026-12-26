#!/bin/sh
# Name: Quick Benchmark
# DontUseFBInk

set -eu
src=/mnt/us/quick-bench
cd "$src"
umask 077
ulimit -c 0
exec >"result-$(date +%Y%m%d-%H%M%S).txt" 2>&1
work=$(mktemp -d /tmp/quick-bench.XXXXXX)
trap 'rc=$?; echo "Exit code: $rc"; cd "$src"; rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
uname -smr
df -k /tmp
cd "$work"
mkdir assets libs ffi common
while read -r archive file; do
    case "$file" in /*|*..*|'') exit 1;; esac
    gzip -dc "$src/$archive" > "$file"
done < "$src/files.txt"
chmod 700 start luajit ink-* flutter-*
unset BENCH_DRY FLUTTER_RGBA START_US BEGIN_US
echo "KOReader $(cat git-rev)"
for kind in counter reader; do
    ln -sf "$kind.so" app.so
    echo "Workload $kind"
    round=0
    order="ink freetype flutter lua"
    if [ "$kind" = reader ]; then order="lua flutter freetype ink"; fi
    for app in $order; do
        ln -sf "$kind-bridge.so" libink.so
        round=$((round+1))
        echo "Run $round $app"
        echo "Run $round $app" >> "$kind.log"
        set -- "./$app-$kind"
        path=$work
        if [ "$app" = freetype ]; then
            ln -sf "$kind-ft.so" libink.so
            set -- "./ink-$kind"
            path="$work:$work/libs"
        elif [ "$app" = lua ]; then
            set -- ./luajit main.lua "$kind"
            path="$work:$work/libs"
        fi
        rc=0
        LD_LIBRARY_PATH="$path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ./start "$@" >run.log 2>&1 || rc=$?
        cat run.log
        if [ "$rc" -ne 0 ]; then exit "$rc"; fi
        awk -f "$src/$kind.awk" run.log >summary.txt
        cat summary.txt
        cat run.log summary.txt >> "$kind.log"
        if [ "$app" = freetype ]; then
            grep -Eq "^glyph_cache hits=[1-9][0-9]* misses=[1-9]" run.log
        fi
    done
    awk -v kind="$kind" -f "$src/compare.awk" "$kind.log"
done
echo 'PASS: eight runs, 68 counter updates and 48 page turns'
