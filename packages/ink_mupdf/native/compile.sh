#!/bin/sh
set -eu
testflag=
case ${INK_MUPDF_TEST:-ON} in
    ON) testflag=-DINK_MUPDF_TEST ;;
    OFF) ;;
    *) echo 'INK_MUPDF_TEST must be ON or OFF' >&2; exit 2 ;;
esac
target=$1
native=$2
src=$PWD/$target/source
out=$PWD/$target
if [ "$target" = mac ]; then
    prefix=
    cc=clang
    cxx=clang++
    lib=libink_mupdf.dylib
    set -- -dynamiclib -Wl,-install_name,@rpath/$lib -Wl,-dead_strip '-Wl,-exported_symbol,_ink_pdf_*'
    probe_rpath=@loader_path
else
    prefix=arm-linux-gnueabihf-
    cc=arm-linux-gnueabihf-gcc
    cxx=arm-linux-gnueabihf-g++
    lib=libink_mupdf.so
    probe_rpath='$ORIGIN'
    # Keep the single bridge mapping resident between worker sessions. QEMU
    # retains translations across dlclose/reload of the large font archive.
    set -- -shared -Wl,-z,nodelete -Wl,-z,defs -Wl,-soname,$lib -Wl,--exclude-libs,ALL -Wl,--gc-sections
fi
make -C "$src" -j4 build=release HAVE_X11=no HAVE_GLUT=no HAVE_CURL=no HAVE_LIBCRYPTO=no \
    mujs=no html=no xps=no svg=no extract=no \
    AR="${prefix}ar" LD="${prefix}ld" CC="$cc" CXX="$cxx" XCFLAGS="-fPIC -ffunction-sections -fdata-sections" libs
"$cc" $testflag -Wall -Wextra -O2 -fPIC -I"$src/include" -c "$native/bridge.c" -o "$out/bridge.o"
"$cxx" "$@" "$out/bridge.o" "$src/build/release/libmupdf.a" \
    "$src/build/release/libmupdf-third.a" -lm -pthread -o "$out/$lib"
if [ -n "$testflag" ]; then
    "$cc" $testflag -Wall -Wextra -O2 "$native/probe.c" -L"$out" -link_mupdf "-Wl,-rpath,$probe_rpath" -o "$out/probe"
fi
if [ "$target" = mac ]; then
    otool -L "$out/$lib"
    if [ -n "$testflag" ]; then "$out/probe"; fi
else
    arm-linux-gnueabihf-readelf -d "$out/$lib" | grep NEEDED
    if [ -n "$testflag" ]; then qemu-arm -L /usr/arm-linux-gnueabihf "$out/probe"; fi
fi
