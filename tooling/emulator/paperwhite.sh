#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
export PATH="/opt/homebrew/bin:/opt/homebrew/opt/e2fsprogs/sbin:/opt/homebrew/opt/e2fsprogs/bin:/usr/local/bin:$PATH"
if [ ! -x build/eink-emulator/eink ] || [ ! -d build/eink-emulator/machines/pw6 ]; then
    echo 'Missing pw6 instance. See tooling/simulator/README.md for setup.' >&2
    exit 1
fi
cd build/eink-emulator
if [ -S machines/pw6/pw6.serial.sock ]; then
    echo 'Paperwhite is already running or its serial socket remains. Check the QEMU window and process before restarting.' >&2
    exit 1
fi
set -- run pw6 --serial-socket --qmp-socket
if [ "$(uname -s)" = Darwin ]; then
    set -- "$@" -- -display cocoa,show-cursor=on,zoom-to-fit=on
fi
exec ./eink "$@"
