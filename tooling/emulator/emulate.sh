#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
export INK_KERNEL=amazon
export INK_APP=counter
test_mode=0
for option in "$@"; do
    case "$option" in
        --koreader) INK_APP=koreader ;;
        --fast) export INK_FAST=1 ;;
        --test) test_mode=1 ;;
        --debian) INK_KERNEL=debian ;;
        *) echo "Usage: ./emulate.sh [--koreader] [--debian] [--fast] [--test]" >&2; exit 2 ;;
    esac
done
if [ "$INK_APP" = koreader ]; then
    mkdir -p build/three build/reader
    if [ ! -f "build/reader/alice.txt" ]; then
     curl -fsSL https://www.gutenberg.org/cache/epub/11/pg11.txt -o "build/reader/alice.txt"
    fi
    echo '01b38ea4c710a84bc18d0bd41271a5a1a92b94e97b2812f4dece97d4a694725e  build/reader/alice.txt' | shasum -a 256 -c -
    if [ ! -f build/three/ko.zip ]; then
        curl -fsSL https://github.com/koreader/koreader/releases/download/v2026.07.1/koreader-kindlehf-v2026.07.1.zip -o build/three/ko.zip
    fi
    echo '3343a916d12f36c01b59df1f65bd83ff5616e6c2a4dfbe919e7fa1400b8b1bbb  build/three/ko.zip' | shasum -a 256 -c -
elif [ ! -f build/InkWidgets.zip ]; then sh build.sh ui; fi
out="$PWD/build/emulator/$INK_KERNEL"
if [ "$INK_APP" = koreader ]; then out="$out-koreader"; fi
mkdir -p "$out"
docker build -q -t ink-arm-linux tooling/emulator
if [ "$INK_KERNEL" = amazon ]; then
    if [ ! -f build/kernel/linux.tar.gz ]; then sh tooling/emulator/sangria-source.sh; fi
    docker build -q -t ink-kernel-builder -f tooling/emulator/Kernel.Dockerfile tooling/emulator
    set -- -v ink-sangria-515:/linux ink-kernel-builder
else
    set -- ink-arm-linux
fi
docker run --rm --network none -v "$PWD:/repo:ro" -v "$out:/out" \
    -e INK_APP -e INK_KERNEL "$@" bash /repo/tooling/emulator/pack.sh
if [ "$test_mode" = 1 ]; then
    if [ "$INK_APP" = koreader ]; then exec python3 -B tooling/emulator/check_reader.py; fi
    exec python3 -B tooling/emulator/host.py --test
fi
exec ./simulate.sh --arm
