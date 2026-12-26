FROM ink-probe-cross
RUN dpkg --add-architecture armhf && apt-get update && \
    apt-get install -y --no-install-recommends qemu-system-arm cpio unzip make linux-kbuild-6.1 && \
    mkdir /guest && cd /guest && apt-get download busybox-static:armhf linux-image-armmp:armhf && \
    kernel=$(dpkg-deb -f linux-image-armmp*.deb Depends | cut -d' ' -f1) && \
    release=${kernel#linux-image-} && \
    apt-get download "$kernel:armhf" "linux-headers-$release:armhf" "linux-headers-${release%-armmp}-common" && \
    for pkg in *.deb; do dpkg-deb -x "$pkg" /guest; done && \
    mv boot/vmlinuz-* /kernel && mv bin/busybox /busybox && \
    mv usr/src/linux-headers-* /usr/src/ && ln -s "/usr/src/linux-headers-$release" /headers && \
    mkdir /modules && find lib/modules -name 'evdev.ko*' -exec cp {} /modules/ \; && \
    grep -E 'CONFIG_(INPUT_EVDEV|INPUT_MT|FB|MODULE_SIG_FORCE)=' boot/config-* && \
    rm -rf /guest /var/lib/apt/lists/*
