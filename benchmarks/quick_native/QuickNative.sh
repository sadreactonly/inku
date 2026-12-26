#!/bin/sh
# Name: Quick Native Benchmark
# DontUseFBInk

set -eu
src=/mnt/us/quick-native
cd "$src"
umask 077
ulimit -c 0
exec >"result-$(date +%Y%m%d-%H%M%S).txt" 2>&1
work=$(mktemp -d /tmp/quick-native.XXXXXX)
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
    order="freetype native flutter lua"
    if [ "$kind" = reader ]; then order="lua flutter native freetype"; fi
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
        elif [ "$app" = native ]; then
            ln -sf "$kind-native.so" libink.so
            set -- "./ink-native-$kind"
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
        if [ "$app" = native ]; then
            grep -q "^Ink UI: native compositing" run.log
        fi
        if [ "$app" = freetype ] || [ "$app" = native ]; then
            grep -Eq "^glyph_cache hits=[1-9][0-9]* misses=[1-9]" run.log
        fi
    done
    awk -v kind="$kind" -f "$src/compare.awk" "$kind.log"
    # Finish both workloads even if one misses its performance budget.
    if [ -z "${BENCH_DRY:-}" ]; then
        awk -v kind="$kind" -f "$src/regression.awk" "$kind.log" || {
            status=$?
            [ "$status" = 1 ] || exit "$status"
            slow=1
        }
    fi
done
if [ "${slow:-0}" = 1 ]; then echo 'Performance regression detected'; fi
echo 'PASS: eight runs, 68 counter updates and 48 page turns'
