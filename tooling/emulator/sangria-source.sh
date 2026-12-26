#!/bin/sh
# Optional source audit. The emulator works offline without the vendor archive.
set -eu
cd "$(dirname "$0")/../.."
mkdir -p build/kernel/source
cd build/kernel
if [ ! -f pw.tar.gz ]; then
    curl -fLsS https://s3.amazonaws.com/kindledownloads/Kindle_src_5.17.1.0.4_4351970007.tar.gz -o pw.tar.gz
fi
echo 'c9fc8701698a005299a86cf7988c5809afbdae2dc294489dae3ca31d974ba3c6  pw.tar.gz' | shasum -a 256 -c -
tar xOf pw.tar.gz gplrelease/linux-5.15.tar.gz > linux.tar.gz
echo '72c28d5dfe4595d3c73a75b575dffe49c8adcd5aadc48d5209701b7cccf8e11b  linux.tar.gz' | shasum -a 256 -c -
tar xf linux.tar.gz -C source Makefile arch/arm/configs/sangria_defconfig \
    arch/arm/boot/dts/mediatek/mt8113-sangria.dts arch/arm/boot/dts/mediatek/sangria.dts \
    arch/arm/boot/dts/mediatek/sangria.dtsi include/linux/hwtcon_ioctl_cmd.h \
    drivers/misc/mediatek/hwtcon_v2 drivers/input/touchscreen/pt5
