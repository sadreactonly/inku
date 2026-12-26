#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
# Freeze the exact three controls used on the Paperwhite, including their bridges.
echo "4f67ce2cf10bdd38ffc5efd923b16eb51c371f429a85514d01083d5f0c268b74  build/QuickNative.zip" | shasum -a 256 -c -
baseline=QuickLatest
case ${1:-} in
  --memory)
    echo "91bf3c19dc2e2130bea3c1a033c24e3b36b6fe8331b1ec02791ee2bb51b40c0d  build/QuickIdle.zip" | shasum -a 256 -c -
    baseline=QuickIdle
    folder=quick-memory
    name=QuickMemory ;;
  --idle)
    echo "9d0ec0974c7eb36e4418c8823921196b40514d52bfc91319e9797eafd8dcd6c1  build/QuickSIMD.zip" | shasum -a 256 -c -
    baseline=QuickSIMD
    folder=quick-idle
    name=QuickIdle ;;
  --simd)
    echo "2d7111d124683c7897f7b1c7bdc83e8846fd6c0bd2ff9898b05eb7c0f96d47f2  build/QuickLatest.zip" | shasum -a 256 -c -
    folder=quick-simd
    name=QuickSIMD ;;
  '') folder=quick-latest; name=QuickLatest ;;
  *) echo 'Usage: build.sh [--simd|--idle|--memory]' >&2; exit 1 ;;
esac
out=$PWD/build/$folder
mkdir -p "$out"
work=$(mktemp -d "$out/build.XXXXXX")
trap 'rm -rf "$work"' EXIT
pkg=$work/package/$folder
mkdir -p "$pkg" "$work/package/documents" "$work/stage/libs" "$work/headers"
unzip -q build/QuickNative.zip 'quick-native/*' -d "$work"
old=$work/quick-native
cp "$old/"*LICENSE* "$old/KOReader-COPYING" "$old/SOURCE.txt" "$old/counter.awk" "$old/reader.awk" "$pkg/"
while read -r archive file; do
    case "$file" in ink-counter|ink-reader|*-ft.so) continue;; esac
    cp "$old/$archive" "$pkg/"
    echo "$archive $file"
    case "$file" in libs/*) gzip -dc "$old/$archive" > "$work/stage/$file";; esac
done < "$old/files.txt" > "$pkg/files.txt"
if [ "$name" != QuickLatest ]; then
    # Keep the native slot for the reference, replacing it with the previous
    # run's Dart executable and matching async bridge, without recompilation.
    baselineFolder=quick-latest
    if [ "$name" = QuickMemory ]; then baselineFolder=quick-idle; fi
    if [ "$name" = QuickIdle ]; then baselineFolder=quick-simd; fi
    for kind in counter reader; do
        unzip -p "build/$baseline.zip" "${baselineFolder}/ink-latest-$kind.gz" > "$pkg/ink-native-$kind.gz"
        unzip -p "build/$baseline.zip" "${baselineFolder}/$kind-latest.so.gz" > "$pkg/$kind-native.so.gz"
    done
fi
dart compile exe --target-os=linux --target-arch=arm packages/ink_ui/example/counter.dart -o "$work/stage/ink-latest-counter"
dart compile exe --target-os=linux --target-arch=arm benchmarks/reader/ink.dart -o "$work/stage/ink-latest-reader"
cp -RL "${FT_HEADERS:-/opt/homebrew/include/freetype2}/." "$work/headers/"
docker run -e name="$name" -v "$work/headers:/ft:ro" --rm --network none -v "$PWD:/repo:ro" -v "$work/stage:/out" -w /out flutter-probe-cross sh -ec '
fb=/repo/build/FBInk
for kind in counter reader; do
  extra=
  if [ "$kind" = reader ]; then extra=-DREADER; fi
  if [ "$name" = QuickIdle ] || [ "$name" = QuickMemory ]; then extra="$extra -DIDLE_BENCH"; fi
  arm-linux-gnueabihf-gcc -pthread $extra -DQUICK_BENCH -I/repo/benchmarks -I/repo/build/flutter-probe -I$fb -D_GNU_SOURCE -DFBINK_FOR_KINDLE -DFBINK_MINIMAL -DFBINK_WITH_BITMAP -DFBINK_WITH_DRAW -O3 -DINK_LINE_PLAN -mfpu=neon -I/ft -shared -fPIC -Wl,-z,defs /repo/benchmarks/quick_latest/poll.c /repo/packages/ink_ui/native/freetype.c /repo/packages/ink_ui/native/composite.c $fb/fbink.c $fb/cutef8/utf8.c $fb/cutef8/dfa.c -Llibs -Wl,-rpath-link,/out/libs -l:libfreetype.so.6 -l:libz.so.1 -lm -o "$kind-latest.so"
done
'
for file in ink-latest-counter ink-latest-reader counter-latest.so reader-latest.so; do
    gzip -nc "$work/stage/$file" > "$pkg/$file.gz"
    echo "$file.gz $file" >> "$pkg/files.txt"
done
if [ "$name" = QuickIdle ]; then
    # Both apps need the same six-second timer. Only the new app uses watch.
    for kind in counter reader; do
        cp "$pkg/$kind-latest.so.gz" "$pkg/$kind-native.so.gz"
    done
fi
sed -e "s/quick-latest/$folder/g" -e "s/Quick Latest Benchmark/Quick ${name#Quick} Benchmark/" \
    benchmarks/quick_latest/QuickLatest.sh > "$work/package/documents/$name.sh"
cp benchmarks/quick_latest/compare.awk "$pkg/"
(cd "$work/package" && zip -q -FS "$out/../$name.zip" "documents/$name.sh" "$folder"/*)
