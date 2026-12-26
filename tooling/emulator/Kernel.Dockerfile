FROM ink-arm-linux
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc libc6-dev bc flex bison libssl-dev libelf-dev perl python3 file rsync && \
    rm -rf /var/lib/apt/lists/*
ENV ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf-
WORKDIR /linux
