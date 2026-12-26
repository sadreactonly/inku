#!/bin/sh
# Name: Flutter Counter
# DontUseFBInk

set -eu
src=/mnt/us/flutter-counter
cd "$src"
exec >result.txt 2>&1
ulimit -c 0
uname -smr
df -k /tmp
work=$(mktemp -d /tmp/flutter-counter.XXXXXX)
trap 'status=$?; echo "Exit code: $status"; cd "$src"; rm -f "$work/counter" "$work/app.so" "$work/libflutter_engine.so" "$work/icudtl.dat" "$work/assets/FontManifest.json" "$work/assets/Roboto-Regular.ttf"; rmdir "$work/assets" "$work"' EXIT
mkdir "$work/assets"
for file in counter app.so libflutter_engine.so icudtl.dat assets/FontManifest.json assets/Roboto-Regular.ttf; do
    gzip -dc "${file##*/}.gz" > "$work/$file"
done
cd "$work"
chmod 700 counter app.so libflutter_engine.so
LD_LIBRARY_PATH="$work${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ./counter
