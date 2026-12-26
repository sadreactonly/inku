#!/bin/sh
# Run inside the cross-build container. QEMU user mode needs an explicit
# second invocation for the counter executable after the timer helper.
set -eu
mkdir -p /mnt/us
cp -R /pkg/flutter-cache /mnt/us/
src=/mnt/us/flutter-cache
cd "$src"
mv start clock-arm
cat >start <<'RUN'
#!/bin/sh
set -eu
clock() { qemu-arm -L /usr/arm-linux-gnueabihf /mnt/us/flutter-cache/clock-arm --clock; }
if [ "$1" = --clock ]; then clock; exit; fi
START_US=$(clock)
echo "exec_us $START_US"
exec qemu-arm -L /usr/arm-linux-gnueabihf -E BENCH_DRY=1 -E START_US="$START_US" "$1"
RUN
sh /pkg/documents/CacheBench.sh || { tail -20 result-*.txt; exit 1; }
tail -6 result-*.txt
grep -q 'PASS: twelve launches' result-*.txt
grep -q 'Exit code: 0' result-*.txt
test -z "$(ls -A /tmp)"

. ./engine.sh
read -r engine_key engine_size <engine.txt
work=/tmp
mkdir /tmp/cache
cd /tmp
echo truncated > "cache/$engine_key"
prepare_engine cold
test "$(wc -c <libflutter_engine.so)" -eq "$engine_size"
mv libflutter_engine.so first
mv "$src/libflutter_engine.so.gz" "$src/disabled"
prepare_engine warm
test first -ef libflutter_engine.so
echo 'Truncated entry rebuilt and warm launch reused the same file without gzip'
