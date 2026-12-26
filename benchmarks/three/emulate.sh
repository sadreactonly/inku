#!/bin/sh
# Run the packaged launcher with its actual ARM binaries in a private tmpfs.
set -eu
cd "$(dirname "$0")/../.."
docker run --rm --network none --tmpfs /tmp:exec,size=64m -v "$PWD/build/three/package:/pkg:ro" flutter-probe-cross sh -ec '
mkdir -p /mnt/us
cp -R /pkg/three-way /mnt/us/
cd /mnt/us/three-way
# QEMU user mode requires explicitly invoking the ARM interpreter for exec.
sed -e "s/unset BENCH_DRY/export BENCH_DRY=1; unset/" \
    -e "s|\./start |qemu-arm -L /usr/arm-linux-gnueabihf |" \
    -e "s|    sleep 1|    :|" /pkg/documents/ThreeWay.sh >/run.sh
sh /run.sh || { tail -20 result-*.txt; exit 1; }
grep -E "^(combined |PASS|Exit code)" result-*.txt
grep -q "^PASS: twelve runs" result-*.txt
'
