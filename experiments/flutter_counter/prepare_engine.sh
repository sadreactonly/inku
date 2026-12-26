#!/bin/sh
# Keep the upstream engine (including symbols) intact for debugging.
set -eu
root=$(cd "$(dirname "$0")/../.." && pwd)
out=$(cd "$1" && pwd)
docker run --rm --network none -v "$root/build/flutter-probe:/engine:ro" \
    -v "$out:/out" -w /out flutter-probe-cross sh -ec '
    arm-linux-gnueabihf-strip --strip-unneeded -o libflutter_engine.so /engine/libflutter_engine.so
    qemu-arm -L /usr/arm-linux-gnueabihf /engine/probe
'
