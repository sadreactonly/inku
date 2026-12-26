#!/bin/bash
set -o pipefail
# Run inside the cross-build image, with only the project mounted read-only.
set -eu
headers=/headers
evdev=/modules/evdev.ko
if [ "$INK_KERNEL" = amazon ]; then
    bash /repo/tooling/emulator/build-kernel.sh
    headers=/linux
    evdev=/linux/drivers/input/evdev.ko
fi
root=$(mktemp -d)
cd "$root"
mkdir -p bin proc sys dev tmp lib mnt/us
cp /busybox bin/
cp /repo/tooling/emulator/init init
chmod 755 init
cp /usr/arm-linux-gnueabihf/lib/{ld-linux-armhf.so.3,libc.so.6,libm.so.6,libdl.so.2,libpthread.so.0,librt.so.1,libgcc_s.so.1,libstdc++.so.6} lib/
if [ "$INK_APP" = koreader ]; then
    mkdir -p var/tmp etc root mnt/us/documents
    unzip -q /repo/build/three/ko.zip -d mnt/us
    cp /repo/build/reader/alice.txt mnt/us/documents/Alice.txt
    cp /usr/arm-linux-gnueabihf/lib/{libresolv.so.2,libutil.so.1,libatomic.so.1} lib/
    cp mnt/us/koreader/libs/libz.so.1 lib/
else
    unzip -q /repo/build/InkWidgets.zip -d mnt/us
    sha256sum mnt/us/ink-ui/{ink-arm.gz,libink.so} mnt/us/documents/InkWidgets.sh
    cp mnt/us/ink-ui/libs/libz.so.1 lib/
fi
cp -R /repo/tooling/emulator /driver
if [ -f /repo/build/kernel/source/include/linux/hwtcon_ioctl_cmd.h ]; then
    arm-linux-gnueabihf-gcc -std=c11 -fsyntax-only -I/repo/build/kernel/source/include /driver/check_sangria.c
    echo "Sangria ARM ioctl ABI matched"
fi
make -s -C "$headers" ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- M=/driver modules
cp "$evdev" /driver/inkpanel.ko .
arm-linux-gnueabihf-gcc -O2 -Wall -Werror /driver/display.c -Llib -l:libz.so.1 -o relay
arm-linux-gnueabihf-gcc -O2 -Wall -Werror /driver/check.c -o check
find . -print0 | cpio --null -o -H newc | gzip -1 > /out/initramfs.gz
