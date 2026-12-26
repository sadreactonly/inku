#!/bin/bash
# Run in the kernel builder. Keep the case-sensitive tree on a Docker volume.
set -euo pipefail
cd /linux
src=/repo/build/kernel/linux.tar.gz
expected=72c28d5dfe4595d3c73a75b575dffe49c8adcd5aadc48d5209701b7cccf8e11b
echo "$expected  $src" | sha256sum -c -
if [ ! -f .ink-source ]; then
    tar xzf "$src"
    # Amazon omits this optional color filter driver but Kconfig still imports it.
    if [ ! -f drivers/misc/mediatek/cfa/Kconfig ]; then
        sed -i '\|^source "drivers/misc/mediatek/cfa/Kconfig"$|d' drivers/misc/mediatek/Kconfig
    fi
    echo "$expected" > .ink-source
fi
test "$(cat .ink-source)" = "$expected"
# The vendor tree unconditionally builds three SoC media engines, even
# without MEDIA_SUPPORT. None of these MMIO devices exists on ARM virt.
if grep -Eq '^obj-y[[:space:]]+\+= mtk-(imgrz|jdec|png)/' drivers/media/platform/Makefile; then
    sed -i -E '/^obj-y[[:space:]]+\+= mtk-(imgrz|jdec|png)\//d' drivers/media/platform/Makefile
fi
# Amazon disables PSCI SYSTEM_OFF for its physical PMIC. ARM virt implements
# PSCI rather than that chip, so reconnect the existing power-off function.
psci=drivers/firmware/psci/psci.c
if ! grep -q 'pm_power_off = psci_sys_poweroff;' "$psci"; then
    sed -i '/^#if 0$/{N;s/^#if 0\nstatic void psci_sys_poweroff/#ifdef CONFIG_ARCH_VIRT\nstatic void psci_sys_poweroff/;}' "$psci"
    sed -i '/register_restart_handler(&psci_sys_reset_nb);/a\
#ifdef CONFIG_ARCH_VIRT\
    pm_power_off = psci_sys_poweroff;\
#endif' "$psci"
fi
config=/repo/tooling/emulator/virt.config
if ! cmp -s "$config" .ink-config || [ ! -s .config ]; then
    make KCONFIG_ALLCONFIG="$config" allnoconfig
    cp "$config" .ink-config
fi
make -s -j"$(( $(nproc) + 1 ))" zImage modules
test "$(cat include/config/kernel.release)" = 5.15.41-ink-virt
cp arch/arm/boot/zImage /out/zImage
cp .config /out/kernel.config
