#!/bin/sh
# Run from the workspace root. INK_CRE_TEST=OFF omits the test inspection code.
set -eu
native=packages/ink_cre/native
out="$PWD/build/ink_cre"
mkdir -p "$out"
revision=3bf141c8f963338121cf5abb3698a3bf6d7181c8
fetch() {
    if [ ! -f "$out/$1" ]; then
        curl -fLsS --retry 2 "$2" -o "$out/$1.part"
        mv "$out/$1.part" "$out/$1"
    fi
    echo "$3  $out/$1" | shasum -a 256 -c -
}
fetch cre.tar.gz "https://codeload.github.com/koreader/crengine/tar.gz/$revision" \
    3749b8f5e62b9f3333615a5cbd7c6b7dc1fc1533646178d985638ad6d1b35d4a
fetch xxhash.h https://raw.githubusercontent.com/Cyan4973/xxHash/v0.8.3/xxhash.h \
    17973c0dc49d9854ca26caa191f0e12f7a424b68858d9a78de3860d959d85e4b
fetch dejavu.deb https://deb.debian.org/debian/pool/main/f/fonts-dejavu/fonts-dejavu-core_2.37-6_all.deb \
    8892669e51aab4dc56682c8e39d8ddb7d70fad83c369344e1e240bf3ca22bb76
if [ ! -d "$out/source" ]; then
    tar -xzf "$out/cre.tar.gz" -C "$out"
    mv "$out/crengine-$revision" "$out/source"
fi
cp packages/ink_ui/native/assets/Roboto* "$out/"
ar p "$out/dejavu.deb" data.tar.xz > "$out/dejavu-data.tar.xz"
tar -xOf "$out/dejavu-data.tar.xz" ./usr/share/fonts/truetype/dejavu/DejaVuSans.ttf > "$out/DejaVuSans.ttf"
tar -xOf "$out/dejavu-data.tar.xz" ./usr/share/doc/fonts-dejavu-core/copyright > "$out/DejaVu_LICENSE.txt"
python3 "$native/fixture.py" "$out/book.epub"
python3 "$native/fixture.py" "$out/other.epub" alternate
python3 "$native/feature_fixtures.py" "$out"
test_mode=${INK_CRE_TEST:-ON}
case ${1:-host} in
    host)
        cmake -S "$native" -B "$out/host" -G Ninja -DSOURCE="$out/source" \
            -DCMAKE_BUILD_TYPE=Release -DINK_CRE_TEST="$test_mode"
        cmake --build "$out/host" -j 6
        if [ "$test_mode" = ON ]; then
            "$out/host/probe" "$out/book.epub" "$out/Roboto-Regular.ttf" "$out/host/page.pgm"
        fi ;;
    arm)
        docker build -t ink-cre-arm "$native"
        docker run --rm --network none -v "$PWD/$native:/native:ro" -v "$out:/out" \
            ink-cre-arm sh /native/arm.sh "$test_mode" ;;
    *) echo "Usage: sh $native/build.sh [host|arm]" >&2; exit 2 ;;
esac
