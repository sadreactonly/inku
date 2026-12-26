#!/bin/sh
set -eu
cd "$(dirname "$0")"
sdk=${FLUTTER_ROOT:-$(dirname "$(command -v flutter)")/..}
cache=$sdk/bin/cache
rev=af7e796e161ae0bb1ff0758c71a7105418bd9ded
test "$(cat "$cache/engine.stamp")" = "$rev"
case "${1:-counter}" in
 pressure) target=pressure; out=$PWD/../../build/pressure ;;
 epub) target=shelf; out=$PWD/../../build/epub-shelf ;;
 shelf) target=shelf; out=$PWD/../../build/bookshelf ;;
 counter) target=main; out=$PWD/../../build/flutter-counter ;;
 reader) target=reader; out=$PWD/../../build/reader ;;
 *) exit 2 ;;
esac
mkdir -p "$out/assets"
flutter pub get --offline
epub=false
if [ "${1:-}" = epub ]; then epub=true; fi
entry="package:flutter_kindle_counter/$target.dart"
if [ "$target" = shelf ] || [ "$target" = pressure ]; then entry="$PWD/benchmark/$target.dart"; fi
"$cache/dart-sdk/bin/dartaotruntime" "$cache/artifacts/engine/darwin-x64/frontend_server_aot.dart.snapshot" \
 --sdk-root "$cache/artifacts/engine/common/flutter_patched_sdk_product/" --target=flutter --target-os=linux \
 --aot --tfa -DEPUB_BENCH="$epub" -Ddart.vm.product=true --packages .dart_tool/package_config.json --output-dill "$out/app.dill" "$entry"
cp "$cache/artifacts/engine/darwin-x64/icudtl.dat" "$out/"
cp "$cache/artifacts/material_fonts/Roboto-Regular.ttf" "$out/assets/"
echo '[{"family":"Roboto","fonts":[{"asset":"Roboto-Regular.ttf"}]}]' > "$out/assets/FontManifest.json"
cp "$cache/artifacts/material_fonts/Roboto_LICENSE.txt" "$out/"
cd "$out"
if [ ! -f snapshot.tar.xz ] && [ -f ../flutter-counter/snapshot.tar.xz ]; then
 cp ../flutter-counter/snapshot.tar.xz .
fi
if [ ! -f snapshot.tar.xz ]; then
 curl -fsSL "https://github.com/ardera/flutter-ci/releases/download/engine/$rev/gen-snapshot-Linux-ARM64-armv7-generic-release.tar.xz" -o snapshot.tar.xz
fi
echo '42f853e47b9ab05b6e205b5406ef6791c98aa7f2873308f7b19949dad88847d8  snapshot.tar.xz' | shasum -a 256 -c -
tar xf snapshot.tar.xz gen_snapshot
docker run --rm --network none -v "$PWD:/out" -w /out flutter-probe-cross ./gen_snapshot --snapshot_kind=app-aot-elf --elf=app.so --strip app.dill
