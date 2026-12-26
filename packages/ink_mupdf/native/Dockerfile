FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    make pkg-config gcc g++-arm-linux-gnueabihf libc6-dev-armhf-cross qemu-user \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /work
