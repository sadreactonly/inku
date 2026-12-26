#!/bin/sh
# Stage only ARM runtime inputs. Run inside ink-cre-arm.
set -eu
cd /out/arm
destination=$1
shift
if [ "$#" -eq 0 ]; then
    set -- read check features
fi
mkdir "$destination/lib"
cp "$@" libink_cre.so ../book.epub ../features-v2.epub ../features-v3.epub \
    ../bare.epub ../malformed.epub ../oversized.epub ../damaged-cover.epub ../Roboto* \
    ../DejaVuSans.ttf ../DejaVu_LICENSE.txt "$destination/"
cd "$destination"
# Resolve the complete ELF dependency tree against the Debian armhf packages.
for file in "$@" libink_cre.so; do
    qemu-arm /lib/ld-linux-armhf.so.3 --library-path /lib/arm-linux-gnueabihf:/usr/arm-linux-gnueabihf/lib --list "./$file" > "$file.deps"
    awk '/=> \// { print $3 }' "$file.deps" | while read -r dep; do
        cp -L "$dep" lib/
    done
done
cp -L /lib/ld-linux-armhf.so.3 lib/
