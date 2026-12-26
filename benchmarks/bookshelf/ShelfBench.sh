#!/bin/sh
# Name: Bookshelf Benchmark
# DontUseFBInk

set -eu
src=/mnt/us/shelf-bench
cd "$src"
umask 077
ulimit -c 0
exec >"result-$(date +%Y%m%d-%H%M%S).txt" 2>&1
work=$(mktemp -d /tmp/shelf-bench.XXXXXX)
trap 'rc=$?; echo "Exit code: $rc"; cd "$src"; rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
uname -smr
df -k /tmp
cd "$work"
mkdir assets libs ffi
while read -r archive file; do
    case "$file" in /*|*..*|'') exit 1;; esac
    gzip -dc "$src/$archive" > "$file"
done < "$src/files.txt"
chmod 700 start luajit ink flutter
unset BENCH_DRY FLUTTER_RGBA START_US BEGIN_US
echo "KOReader $(cat git-rev)"
apps="ink flutter lua"
if [ -f baseline ]; then
    chmod 700 baseline
    echo "Cover records $(wc -l < books.tsv)"
    apps="baseline ink flutter lua"
fi
for app in $apps; do
    echo "Run $app"
    path=$work:$work/libs
    case "$app" in
        ink|baseline) set -- "./$app" ;;
        flutter) set -- ./flutter; path=$work ;;
        lua) set -- ./luajit main.lua ;;
    esac
    rc=0
    LD_LIBRARY_PATH="$path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ./start "$@" >run.log 2>&1 || rc=$?
    cat run.log
    if [ "$rc" -ne 0 ]; then exit "$rc"; fi
    if [ "$app" = ink ] || [ "$app" = baseline ]; then
        grep -q '^Ink UI: native compositing' run.log
        grep -q '^Ink UI: event-driven input' run.log
    fi
    if [ "$app" = ink ] && [ -f baseline ]; then
        grep -q "^Ink UI: native image scaling" run.log
        grep -Eq "^thumbnails hits=[1-9][0-9]* misses=[1-9]" run.log
    fi
    if [ -f covers.bin ] && [ "$app" = ink ]; then
        grep -Eq "^thumbnails hits=45 misses=288 evictions=270 " run.log
    fi
    awk -v app="$app" -f "$src/compare.awk" run.log >summary.txt
    cat summary.txt
    cat summary.txt >> totals
done
awk '/^summary /{split($4,t,"=");ms[$2]=t[2]} END{
    if(ms["ink"]<=0 || ms["lua"]<=0 || ms["flutter"]<=0)exit 1
    if(ms["baseline"]>0)printf "median time relative to previous ink_ui: optimized %.3fx\n",ms["ink"]/ms["baseline"]
    printf "median time relative to LuaJIT: ink_ui %.3fx Flutter %.3fx\n",ms["ink"]/ms["lua"],ms["flutter"]/ms["lua"]
}' totals
if [ -f covers.bin ]; then
    echo 'PASS: 4 launches, 144 page turns, 252 distinct JPEGs'
elif [ -f baseline ]; then
    echo 'PASS: 4 launches, 48 page turns, 12 jumps'
else
    echo 'PASS: 3 launches, 36 page turns, 9 jumps'
fi
