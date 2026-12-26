#!/bin/sh
set -eu
cd "$(dirname "$0")"
src=$PWD
sdk=${FLUTTER_ROOT:-$(dirname "$(command -v flutter)")/..}
rev=af7e796e161ae0bb1ff0758c71a7105418bd9ded
if [ "$(cat "$sdk/bin/cache/engine.stamp")" != "$rev" ]; then
    echo "Expected Flutter engine $rev. Set FLUTTER_ROOT to a matching SDK." >&2
    exit 1
fi
mkdir -p ../../build/flutter-probe
cp "$sdk/engine/src/flutter/shell/platform/embedder/embedder.h" ../../build/flutter-probe/
cd ../../build/flutter-probe
if [ ! -f engine.tar.xz ]; then
    curl -fsSL "https://github.com/ardera/flutter-ci/releases/download/engine/$rev/engine-armv7-generic-release.tar.xz" -o engine.tar.xz.part
    mv engine.tar.xz.part engine.tar.xz
fi
echo 'c3a643fff8ce6307abdcca2193e8b547cd7a573008c0c87eb0388221fe68b047  engine.tar.xz' | shasum -a 256 -c -
tar xf engine.tar.xz libflutter_engine.so
docker build -q -t flutter-probe-cross - <<'DOCKER'
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc-arm-linux-gnueabihf libc6-dev-armhf-cross qemu-user
DOCKER
docker run --rm --network none -v "$src:/src:ro" -v "$PWD:/out" -w /out flutter-probe-cross sh -ec '
    arm-linux-gnueabihf-gcc -Wall -Wextra -Werror -O2 -I. /src/probe.c -ldl -o probe
    qemu-arm -L /usr/arm-linux-gnueabihf ./probe
'
mkdir -p package/documents package/flutter-probe
cp "$src/FlutterProbe.sh" package/documents/
echo "$rev" > package/flutter-probe/revision.txt
for file in probe libflutter_engine.so; do
    gzip -nc "$file" > "package/flutter-probe/$file.gz"
done
cd package
zip -q -FS ../../FlutterProbe.zip documents/FlutterProbe.sh flutter-probe/revision.txt flutter-probe/probe.gz flutter-probe/libflutter_engine.so.gz
