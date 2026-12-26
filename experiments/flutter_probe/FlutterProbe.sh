#!/bin/sh
# Name: Flutter Engine Probe
# DontUseFBInk

set -eu
cd /mnt/us/flutter-probe
exec >result.txt 2>&1
ulimit -c 0
uname -smr
cat revision.txt
df -k /tmp
work=$(mktemp -d /tmp/flutter-probe.XXXXXX)
trap 'status=$?; echo "Exit code: $status"; rm -f "$work/probe" "$work/libflutter_engine.so"; rmdir "$work"' EXIT
gzip -dc probe.gz > "$work/probe"
gzip -dc libflutter_engine.so.gz > "$work/libflutter_engine.so"
chmod 700 "$work/probe" "$work/libflutter_engine.so"
cd "$work"
./probe
