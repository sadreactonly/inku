FROM debian:bookworm-slim
RUN dpkg --add-architecture armhf && apt-get update && apt-get install -y --no-install-recommends \
    g++-arm-linux-gnueabihf cmake ninja-build pkg-config qemu-user \
    libfreetype-dev:armhf zlib1g-dev:armhf libpng-dev:armhf libjpeg-dev:armhf \
    libharfbuzz-dev:armhf libfribidi-dev:armhf
