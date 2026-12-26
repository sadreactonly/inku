#!/bin/sh
# Assemble a fresh, allowlisted SDK. Never copy the checkout's build tree.
set -eu
cd "$(dirname "$0")/../.."
[ "$(uname -sm)" = 'Darwin arm64' ] || { echo 'Build on Apple Silicon macOS.' >&2; exit 1; }
: "${DART_SDK:?Set DART_SDK to a standalone Dart SDK directory}"
out="$PWD/build/release"
mkdir -p "$out"
stage=$(mktemp -d "$out/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
sdk="$stage/inku"
ui="$sdk/packages/ink_ui"
app="$sdk/runtime/Ink UI Simulator.app"
mkdir -p "$sdk/tooling/cli" "$sdk/tooling/skills" "$sdk/tooling/emulator" "$ui" "$app/Contents/MacOS"
export COPYFILE_DISABLE=1
cp -R bin ink build.sh LICENSE "$sdk/"
cp -R tooling/cli/inku.dart tooling/cli/templates tooling/cli/build.sh tooling/cli/InkCounter.sh "$sdk/tooling/cli/"
cp -R tooling/skills/ink "$sdk/tooling/skills/"
cp tooling/emulator/run-counter.sh "$sdk/tooling/emulator/"
cp -R packages/ink_ui/lib packages/ink_ui/example packages/ink_ui/native "$ui/"
sed -e '/^resolution: workspace/d' -e '/^dev_dependencies:/,$d' packages/ink_ui/pubspec.yaml > "$ui/pubspec.yaml"
cp -R "$DART_SDK" "$sdk/dart-sdk"
cp tooling/simulator/Info.plist "$app/Contents/"
export MACOSX_DEPLOYMENT_TARGET=14.0
swiftc -O tooling/simulator/main.swift -o "$app/Contents/MacOS/InkSimulator"
ft="$stage/freetype-2.14.1"
source="$out/freetype-2.14.1.tar.xz"
if [ ! -f "$source" ]; then
    curl -fsSL https://download.savannah.gnu.org/releases/freetype/freetype-2.14.1.tar.xz -o "$source"
fi
echo "32427e8c471ac095853212a37aef816c60b42052d4d9e48230bab3bdf2936ccc  $source" | shasum -a 256 -c -
tar -xf "$source" -C "$stage"
cmake -S "$ft" -B "$stage/ft-build" -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF \
    -DFT_DISABLE_BZIP2=ON -DFT_DISABLE_BROTLI=ON -DFT_DISABLE_PNG=ON -DFT_DISABLE_HARFBUZZ=ON
cmake --build "$stage/ft-build" --parallel 4
clang -O3 -dynamiclib -DINK_SIMULATOR -DINK_LINE_PLAN -I"$stage/ft-build/include" -I"$ft/include" \
    tooling/simulator/display.c packages/ink_ui/native/freetype.c packages/ink_ui/native/composite.c \
    "$stage/ft-build/libfreetype.a" -lz \
    -install_name @rpath/libink.dylib -o "$sdk/runtime/libink.dylib"
if otool -L "$sdk/runtime/libink.dylib" "$app/Contents/MacOS/InkSimulator" | grep -E '^[[:space:]]+/(opt|Users|usr/local)/'; then
    echo 'Unexpected non-system runtime dependency.' >&2
    exit 1
fi
cp "$ft/docs/FTL.TXT" "$sdk/runtime/FTL.txt"
cp tooling/release/NOTICE.md "$sdk/"
for target in "$sdk/runtime/libink.dylib" "$app"; do
    if [ -n "${INKU_SIGN_IDENTITY:-}" ]; then
        codesign --force --options runtime --timestamp --sign "$INKU_SIGN_IDENTITY" "$target"
    else
        codesign --force --sign - "$target"
    fi
    codesign --verify --strict "$target"
done
archive=inku-macos-arm64.zip
(cd "$stage" && zip -q -1 -r "$archive" inku -x '*/.DS_Store' '*/__pycache__/*' '*/.dart_tool/*')
mv "$stage/$archive" "$out/"
cp build/ide/ink-ui-wizard-vscode.vsix build/ide/ink-ui-wizard-android-studio.zip "$out/"
cd "$out"
for file in "$archive" ink-ui-wizard-vscode.vsix ink-ui-wizard-android-studio.zip; do
    shasum -a 256 "$file" > "$file.sha256"
done
cat "$archive.sha256"
