#!/bin/sh
# Name: Ink Dart Test
# DontUseFBInk

cd /mnt/us/ink-probe || exit 1
ulimit -c 0
{
    uname -smr
    if [ -r /etc/prettyversion.txt ]; then
        cat /etc/prettyversion.txt
    fi
    ls /lib/ld-linux*.so* /lib/libc.so.6
    if [ -f ink-arm.gz ]; then
        executable=$(mktemp /tmp/ink-probe.XXXXXX) || exit 1
        trap 'rm -f "$executable"' EXIT
        gzip -dc ink-arm.gz > "$executable" && chmod 700 "$executable" && "$executable"
    else
        ./probe-arm
    fi
    status=$?
    echo "Exit code: $status"
} > result.txt 2>&1
if [ "$status" -eq 0 ]; then
    sleep 5
fi
exit "$status"
