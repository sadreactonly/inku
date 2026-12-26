#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
entry=${1:-packages/ink_ui/example/counter.dart}
case "$entry" in
    example/*) if [ ! -f "$entry" ]; then entry="packages/ink_ui/$entry"; fi ;;
esac
if [ "$entry" != --arm ] && [ ! -f "$entry" ]; then echo "Usage: sh simulate.sh [path/to/app.dart]" >&2; exit 2; fi
out="$PWD/build/simulator"
bundle="$out/Ink UI Simulator.app/Contents"
if [ "$entry" = --arm ]; then bundle="$out/Ink ARM Emulator.app/Contents"; fi
mkdir -p "$bundle/MacOS"
cp tooling/simulator/Info.plist "$bundle/"
if [ ! -x "$bundle/MacOS/InkSimulator" ] || [ tooling/simulator/main.swift -nt "$bundle/MacOS/InkSimulator" ]; then
    swiftc tooling/simulator/main.swift -o "$bundle/MacOS/InkSimulator"
fi
if [ "$entry" = --arm ]; then
    sed -e 's/dev.inkui.simulator/dev.inkui.emulator/' -e 's/Ink UI Simulator/Ink ARM Emulator/' tooling/simulator/Info.plist > "$bundle/Info.plist"
    exec "$bundle/MacOS/InkSimulator" "$(command -v python3)" build/InkWidgets.zip --arm
fi
[ -f .dart_tool/package_config.json ] || dart pub get
if ! pkg-config --exists freetype2; then
    echo 'Install FreeType and pkg-config with brew install freetype pkg-config' >&2
    exit 1
fi
clang -O3 -dynamiclib -DINK_SIMULATOR -DINK_LINE_PLAN tooling/simulator/display.c packages/ink_ui/native/freetype.c packages/ink_ui/native/composite.c \
    $(pkg-config --cflags --libs freetype2) -o "$out/libink.dylib"
export INK_FONT="$PWD/packages/ink_ui/native/assets/Roboto-Regular.ttf"
exec "$bundle/MacOS/InkSimulator" "$(command -v dart)" "$entry" "$out/libink.dylib"
