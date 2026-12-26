#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
# Reuse the gzip benchmark binary, including its automatic first-frame exit.
base=build/startup/package/flutter-startup
if [ ! -f "$base/counter.gz" ]; then sh benchmarks/startup/build.sh; fi
out=build/cache-bench
pkg=$out/package/flutter-cache
mkdir -p "$pkg" "$out/package/documents"
cp "$base"/*.gz "$base/start" "$base/FBInk-LICENSE" "$base/Roboto_LICENSE.txt" "$pkg/"
cp benchmarks/startup/sample.awk benchmarks/cache/engine.sh benchmarks/cache/compare.awk "$pkg/"
cp benchmarks/cache/CacheBench.sh "$out/package/documents/"
gzip -dc "$pkg/libflutter_engine.so.gz" > "$out/engine.so"
key=$(shasum -a 256 "$out/engine.so" | awk '{print $1}')
echo "$key $(wc -c < "$out/engine.so")" > "$pkg/engine.txt"
cd "$out/package"
zip -q -FS ../../CacheBench.zip documents/CacheBench.sh flutter-cache/*
