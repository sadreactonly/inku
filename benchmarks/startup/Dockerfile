FROM flutter-probe-cross AS decoder
RUN dpkg --add-architecture armhf && apt-get update && \
    apt-get install -y --no-install-recommends liblzma-dev:armhf
COPY unxz.c /unxz.c
RUN arm-linux-gnueabihf-gcc -O2 -s /unxz.c /usr/lib/arm-linux-gnueabihf/liblzma.a -pthread -o /unxz

# Keep QEMU on the cross toolchain's original ARM sysroot.
FROM flutter-probe-cross
COPY --from=decoder /unxz /unxz
COPY --from=decoder /usr/share/doc/liblzma-dev/copyright /XZ-LICENSE
