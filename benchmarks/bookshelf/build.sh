#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
echo "09fec13a5f303d6121f002a1dcbe82df99f3cb4b950da53cec0788c23e4bf41c  build/QuickMemory.zip" | shasum -a 256 -c -
target=shelf
folder=shelf-bench
name=ShelfBench
epub=false
out=$PWD/build/bookshelf
case ${1:-} in
 --pressure)
    target=pressure
    folder=cover-pressure
    name=CoverPressure
    out=$PWD/build/pressure
    ;;
 --epub)
    target=epub
    folder=epub-shelf
    name=EpubShelf
    epub=true
    out=$PWD/build/epub-shelf
    echo "fe5ab826a0ca1a58ab9dbce8ed46f9404a6d3c6d9253a4cc5fa5672fb398c3bf  build/epub-shelf/baseline" | shasum -a 256 -c -
    python3 benchmarks/bookshelf/epub.py "${EPUB_LIBRARY:-$HOME/Calibre Library}" "$out"
    ;;
 '') ;;
 *) exit 2 ;;
esac
mkdir -p "$out"
sh experiments/flutter_counter/compile.sh "$target" >"$out/flutter-build.log" 2>&1 || { tail -25 "$out/flutter-build.log"; exit 1; }
work=$(mktemp -d "$out/build.XXXXXX")
trap 'rm -rf "$work"' EXIT
pkg=$work/package/$folder
stage=$work/stage
mkdir -p "$pkg" "$work/package/documents" "$stage/libs" "$work/headers"
unzip -q build/QuickMemory.zip 'quick-memory/*' -d "$work"
old=$work/quick-memory
cp "$old/"*LICENSE* "$old/KOReader-COPYING" "$old/SOURCE.txt" "$pkg/"
while read -r archive file; do
    case "$file" in assets/*|ffi/*|libs/*|git-rev|icudtl.dat|libflutter_engine.so|luajit|setupkoenv.lua|start) ;; *) continue;; esac
    cp "$old/$archive" "$pkg/"
    echo "$archive $file"
    case "$file" in libs/*|libflutter_engine.so) gzip -dc "$old/$archive" > "$stage/$file";; esac
done < "$old/files.txt" > "$pkg/files.txt"
cp "$out/app.so" benchmarks/three/ui.lua "$stage/"
extra=
flags=
if [ "$target" = pressure ]; then
    flags=-DPRESSURE_BENCH
    dart benchmarks/pressure/generate.dart "$stage"
    cp benchmarks/pressure/pressure.lua "$stage/shelf.lua"
    ko=build/three/koreader
    cp "$ko/ffi/jpeg.lua" "$ko/ffi/turbojpeg_h.lua" "$stage/"
    cp "$ko/libs/libturbojpeg.so.0.5.0" "$stage/"
    for file in ffi/jpeg.lua ffi/turbojpeg_h.lua libs/libturbojpeg.so.0.5.0; do
        archive=${file##*/}.gz
        gzip -nc "$stage/${file##*/}" > "$pkg/$archive"
        echo "$archive $file" >> "$pkg/files.txt"
    done
    extra="baseline books.tsv covers.bin"
    dart compile exe -DEPUB_BENCH=true -DINK_LEGACY_IMAGES=true --target-os=linux --target-arch=arm benchmarks/pressure/ink.dart -o "$stage/baseline"
    dart compile exe -DEPUB_BENCH=true --target-os=linux --target-arch=arm benchmarks/pressure/ink.dart -o "$stage/ink"
else
    cp benchmarks/bookshelf/shelf.lua "$stage/"
    dart compile exe -DEPUB_BENCH="$epub" -DSHELF_BENCH=true --target-os=linux --target-arch=arm packages/ink_ui/example/bookshelf.dart -o "$stage/ink"
fi
echo 'require("ui").run("shelf")' >"$stage/main.lua"
cp -RL "${FT_HEADERS:-/opt/homebrew/include/freetype2}/." "$work/headers/"
docker run -e extra_flags="$flags" -v "$work/headers:/ft:ro" --rm --network none -v "$PWD:/repo:ro" -v "$stage:/out" -w /out flutter-probe-cross sh -ec '
cc=arm-linux-gnueabihf-gcc
fb=/repo/build/FBInk
flags="$extra_flags -DSHELF_BENCH -DQUICK_BENCH -DREADER -I/repo/benchmarks -I/repo/build/flutter-probe -I$fb -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW -O3 -mfpu=neon"
common="$fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c"
$cc $flags -pthread -DINK_LINE_PLAN -I/ft -shared -fPIC -Wl,-z,defs /repo/benchmarks/quick_latest/poll.c /repo/packages/ink_ui/native/freetype.c /repo/packages/ink_ui/native/composite.c $common -Llibs -Wl,-rpath-link,/out/libs -l:libfreetype.so.6 -l:libz.so.1 -lm -o libink.so
$cc $flags /repo/experiments/flutter_counter/runner.c $common -L. -lflutter_engine -pthread -lm -o flutter
'
if [ "$epub" = true ]; then
    cp "$out/baseline" "$out/books.tsv" "$out/covers.y8" "$stage/"
    extra="baseline books.tsv covers.y8"
fi
for file in $extra app.so ink libink.so flutter ui.lua shelf.lua main.lua; do
    gzip -nc "$stage/$file" > "$pkg/$file.gz"
    echo "$file.gz $file" >> "$pkg/files.txt"
done
if [ "$target" = pressure ]; then
    sed -e "s/shelf-bench/cover-pressure/g" -e "s/Name: Bookshelf Benchmark/Name: Cover Pressure Benchmark/" benchmarks/bookshelf/ShelfBench.sh > "$work/package/documents/$name.sh"
elif [ "$epub" = true ]; then
    sed -e "s/shelf-bench/epub-shelf/g" -e "s/Name: Bookshelf Benchmark/Name: EPUB Shelf Benchmark/" benchmarks/bookshelf/ShelfBench.sh > "$work/package/documents/$name.sh"
else
    cp benchmarks/bookshelf/ShelfBench.sh "$work/package/documents/"
fi
if [ "$target" = pressure ]; then cp benchmarks/pressure/compare.awk "$pkg/"; else cp benchmarks/bookshelf/compare.awk "$pkg/"; fi
(cd "$work/package" && zip -q -FS "$out/../$name.zip" "documents/$name.sh" "$folder"/*)
