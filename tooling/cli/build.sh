#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
sdk=$PWD
project=$PWD
build_dir="$PWD/build"
case "${1:-probe}" in
    codex) target=codex; name=InkCodex; source=counter.c; entry=apps/ink_codex/bin/main.dart; title=InkCodex ;;
    probe) target=probe; name=InkProbe; source=display.c; entry=packages/ink_ui/example/legacy_probe.dart ;;
    counter) target=counter; name=InkCounter; source=counter.c; entry=packages/ink_ui/example/legacy_counter.dart ;;
    ui) target=ui; name=InkWidgets; source=counter.c; entry=packages/ink_ui/example/counter.dart; title='Ink Widgets' ;;
    device) target=device; name=InkDevice; source=counter.c; entry=packages/ink_device/example/inspector.dart; title='Device Inspector' ;;
    gallery) target=gallery; name=InkGallery; source=counter.c; entry=packages/ink_ui/example/gallery.dart; title='Ink Gallery' ;;
    field-notes) target=field-notes; name=InkFieldNotes; source=counter.c; entry=packages/ink_ui/example/field_notes.dart; title='Field Notes' ;;
    note) target=reading-note; name=InkReadingNote; source=counter.c; entry=packages/ink_ui/example/reading_note.dart; title='Reading Note' ;;
    reading) target=reading; name=InkReading; source=counter.c; entry=packages/ink_ui/example/reading.dart; title='Ink Reading' ;;
    reader) target=reader; name=InkReader; source=counter.c; entry=benchmarks/reader/ink.dart; title='Ink Reader' ;;
    project)
        [ "$#" -eq 3 ] || { echo 'Usage: sh build.sh project DIRECTORY NAME' >&2; exit 2; }
        project=$2
        case "$3" in ''|*[!a-z0-9_]*) echo 'Invalid project name.' >&2; exit 2 ;; esac
        target="project-$3"
        name="InkUI_$3"
        title=$(printf '%s\n' "$3" | awk -F_ '{
            for (i = 1; i <= NF; i++)
                printf "%s%s%s", (i == 1 ? "" : " "), toupper(substr($i, 1, 1)), substr($i, 2)
            printf "\n"
        }')
        source=counter.c
        entry=bin/main.dart
        build_dir="$project/build"
        ;;
    *) echo "Usage: sh build.sh [probe|counter|ui|device|gallery|field-notes|note|reading|reader]" >&2; exit 1 ;;
esac
profile=false
panel=false
case "${2:-}" in
    --profile|--profile-panel)
        [ -n "${title:-}" ] && [ "$1" != project ] || exit 2
        profile=true
        if [ "$2" = --profile-panel ]; then panel=true; fi
        name="${name}Profile"
        title="$title Profile"
        ;;
esac
output=ink-$target
if [ "$profile" = true ]; then output="$output-profile"; fi
mkdir -p "$build_dir/$output" "$build_dir/documents"
revision=c5235d1ba7d6b939924cca2508ec91f2e15eec03
if [ ! -d build/FBInk/.git ]; then
    git clone --no-checkout https://github.com/NiLuJe/FBInk.git build/FBInk
    git -C build/FBInk checkout --detach "$revision"
fi
if [ "$(git -C build/FBInk rev-parse HEAD)" != "$revision" ]; then
    echo "Expected FBInk revision $revision in build/FBInk" >&2
    exit 1
fi
git -C build/FBInk submodule update --init font8x8 stb
renderer=legacy
if [ -n "${title:-}" ]; then
    renderer=native
    sh packages/ink_ui/native/prepare_fonts.sh "$build_dir/$output"
fi
docker build -t ink-probe-cross packages/ink_ui/native
docker run --rm --network none -v "$PWD/build/FBInk:/fbink:ro" \
    -v "$build_dir/$output:/out" -e INK_RENDERER="$renderer" -e INK_SOURCE="$source" ink-probe-cross
if [ "$target" = reader ]; then
    book="build/$output/alice.txt"
    if [ ! -f "$book" ]; then
        curl -fsSL https://www.gutenberg.org/cache/epub/11/pg11.txt -o "$book"
    fi
    printf '%s  %s\n' 01b38ea4c710a84bc18d0bd41271a5a1a92b94e97b2812f4dece97d4a694725e "$book" | shasum -a 256 -c -
    clang -O2 -DPAGINATE -Ibuild/FBInk benchmarks/reader/font.c -o "build/$output/metrics"
    (cd "build/$output" && python3 ../../benchmarks/reader/paginate.py)
fi
(cd "$project" && dart pub get &&
    dart compile exe -DINK_PROFILE="$profile" -DINK_PROFILE_PANEL="$panel" --target-os=linux --target-arch=arm "$entry" -o "$build_dir/$output/$target-arm")
gzip -c "$build_dir/$output/$target-arm" > "$build_dir/$output/ink-arm.gz"
if [ -n "${title:-}" ]; then
    if [ "$profile" = true ]; then
        sed 's/^exec >result.txt/exec >"profile-$(date +%Y%m%d-%H%M%S)-$$.txt"/' tooling/cli/InkCounter.sh > "$build_dir/$output/launcher.sh"
        launcher="$build_dir/$output/launcher.sh"
    else
        launcher=tooling/cli/InkCounter.sh
    fi
    sed "s/Ink Counter/$title/g; s/ink-counter/$output/g" "$launcher" > "$build_dir/documents/$name.sh"
else
    cp "tooling/cli/$name.sh" "$build_dir/documents/"
fi
cp "$sdk/build/FBInk/LICENSE" "$build_dir/$output/FBInk-LICENSE"
cd "$build_dir"
set --
if [ "$renderer" = native ]; then
    set -- "$output/assets/Roboto-Regular.ttf" "$output/assets/Roboto_LICENSE.txt" \
        "$output/libs/libfreetype.so.6" "$output/libs/libz.so.1" "$output/libs/NOTICE.txt" \
        "$output/libs/libturbojpeg.so.0.5.0" "$output/libs/TurboJPEG-LICENSE.md" "$output/libs/README.ijg"
fi
if [ "$target" = reader ]; then set -- "$@" "$output/book.json"; fi
zip -q -FS "$name.zip" "documents/$name.sh" "$output/ink-arm.gz" "$output/libink.so" "$output/FBInk-LICENSE" "$@"
