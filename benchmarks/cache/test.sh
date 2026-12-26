#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
sh benchmarks/cache/build.sh
docker run --rm --network none -v "$PWD/build/cache-bench/package:/pkg:ro" \
    -v "$PWD/benchmarks/cache:/test:ro" --tmpfs /tmp:exec,size=64m flutter-probe-cross sh /test/emulate.sh
