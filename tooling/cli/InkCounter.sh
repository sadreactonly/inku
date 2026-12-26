#!/bin/sh
# Name: Ink Counter
# DontUseFBInk

cd /mnt/us/ink-counter || exit 1
if command -v flock >/dev/null 2>&1; then
    mkdir -p -m 755 /tmp/ink-ui-display || exit 1
    exec 9</tmp/ink-ui-display
    if ! flock -n 9; then
        echo 'Close the running ink_ui app before opening another one.' >&2
        exit 75
    fi
fi
exec >result.txt 2>&1
ulimit -c 0
executable=$(mktemp /tmp/ink-counter.XXXXXX) || exit 1
stage=
trap 'rm -f "$executable"; [ -z "$stage" ] || rm -r "$stage"' EXIT
# A noexec user store also prevents mapping native libraries.
if awk '$2 == "/mnt/us" && $4 ~ /(^|,)noexec(,|$)/ { found=1 } END { exit !found }' /proc/mounts; then
    stage=$(mktemp -d /tmp/ink-runtime.XXXXXX) || exit 1
    cp libink.so "$stage/" || exit 1
    for entry in assets libs book.json; do
        if [ -e "$entry" ]; then cp -R "$entry" "$stage/" || exit 1; fi
    done
fi
gzip -dc ink-arm.gz >"$executable" && chmod 700 "$executable" || exit 1
if [ -n "$stage" ]; then cd "$stage" || exit 1; fi
if [ -d "$PWD/libs" ]; then
    export LD_LIBRARY_PATH="$PWD/libs${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
"$executable"
status=$?
echo "Exit code: $status"
exit "$status"
