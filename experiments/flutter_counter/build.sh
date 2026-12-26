#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ ! -f ../../build/flutter-probe/libflutter_engine.so ] || [ ! -f ../../build/FBInk/fbink.c ]; then
    echo 'Run sh experiments/flutter_probe/build.sh and sh build.sh probe from the repository root first.' >&2
    exit 1
fi
sh compile.sh
sh test.sh
src=$PWD
cd ../../build/flutter-counter
mkdir -p package/documents package/flutter-counter
cp "$src/FlutterCounter.sh" package/documents/
cp ../FBInk/LICENSE package/flutter-counter/FBInk-LICENSE
for file in counter app.so libflutter_engine.so icudtl.dat assets/FontManifest.json assets/Roboto-Regular.ttf; do
    gzip -nc "$file" > "package/flutter-counter/${file##*/}.gz"
done
cd package
zip -q -FS ../../FlutterCounter.zip documents/FlutterCounter.sh flutter-counter/*.gz flutter-counter/FBInk-LICENSE
