#!/bin/sh
set -eu
cd /out
# Resolve ARM libraries even though CMake runs on the container's host CPU.
export PKG_CONFIG_LIBDIR=/usr/lib/arm-linux-gnueabihf/pkgconfig:/usr/share/pkgconfig
cmake -S /native -B arm -G Ninja -DCMAKE_SYSTEM_NAME=Linux \
    -DCMAKE_CXX_COMPILER=arm-linux-gnueabihf-g++ -DCMAKE_BUILD_TYPE=Release \
    -DSOURCE=/out/source -DINK_CRE_TEST="$1"
cmake --build arm -j 5
arm-linux-gnueabihf-readelf -d arm/libink_cre.so | grep NEEDED
arm-linux-gnueabihf-readelf -V arm/libink_cre.so | grep 'Name:'
if [ "$1" = ON ]; then
    qemu-arm /lib/ld-linux-armhf.so.3 \
        --library-path /lib/arm-linux-gnueabihf:/usr/arm-linux-gnueabihf/lib \
        arm/probe book.epub /out/Roboto-Regular.ttf arm/page.pgm
fi
