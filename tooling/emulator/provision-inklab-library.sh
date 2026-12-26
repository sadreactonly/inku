#!/bin/sh
# Provision the Library tile on a running InkLab Paperwhite 6 (5.20.1).
set -eu
cd "$(dirname "$0")/../.."
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
name=${1:-}
port=${2:-2222}
mode=${3:-}
if [ "$#" -gt 3 ] || { [ -n "$mode" ] && [ "$mode" != --handlers-only ]; }; then
    echo "Usage: $0 MACHINE [USB_SSH_PORT] [--handlers-only]" >&2
    exit 2
fi
case "$name" in
    ''|*[!a-zA-Z0-9_-]*) echo "Usage: $0 MACHINE [USB_SSH_PORT] [--handlers-only]" >&2; exit 2 ;;
esac
case "$port" in
    ''|*[!0-9]*) echo 'USB SSH port must be numeric.' >&2; exit 2 ;;
esac
inklab_root=${INKLAB_ROOT:-"$PWD/../inklab"}
root=$(cat "$inklab_root/local/backend")
python3 - "$root/machines/$name/machine.json" "$name" <<'PY'
import json
import sys

with open(sys.argv[1]) as stream:
    machine = json.load(stream)
if (machine['name'], machine['model'], machine['firmware_version']) != (
    sys.argv[2], 'kindle-paperwhite-6', '5.20.1'
):
    sys.exit('Select an InkLab Paperwhite 6 guest with firmware 5.20.1.')
PY
if [ ! -S "$root/machines/$name/$name.serial.sock" ]; then
    echo "Start $name in InkLab Device Hub first." >&2
    exit 1
fi
guest() {
    ssh -F /dev/null -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=5 \
        -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$root/build/$name-hosts" \
        -i "$root/build/ssh/id_ed25519" -p "$port" root@127.0.0.1 "$@"
}
archive="$PWD/build/inklab-hotfix.bin"
mkdir -p build
stage=$(mktemp -d "$PWD/build/library-setup.XXXXXX")
trap 'rm -rf "$stage"' EXIT
if [ ! -f "$archive" ]; then
    curl -fL 'https://github.com/KindleModding/Hotfix/releases/download/2.5.0/Update_hotfix_universal.bin' -o "$stage/hotfix.bin"
    printf '%s  %s\n' 94d5c05254b70c4905392515411f620168ac238db62c7dcbc48a1e31d5de6c59 "$stage/hotfix.bin" | shasum -a 256 -c -
    mv "$stage/hotfix.bin" "$archive"
fi
printf '%s  %s\n' 94d5c05254b70c4905392515411f620168ac238db62c7dcbc48a1e31d5de6c59 "$archive" | shasum -a 256 -c -
kindletool=${KINDLETOOL:-"$PWD/build/KindleTool/KindleTool/Release/kindletool"}
if [ ! -x "$kindletool" ]; then kindletool=$(command -v kindletool); fi
"$kindletool" extract "$archive" "$stage/hotfix" >"$stage/extract.log" 2>&1 || {
    cat "$stage/extract.log" >&2
    exit 1
}
for member in bin/sh_integration_launcher lib/sh_integration_extractor.so; do
    tar -xOf "$stage/hotfix/kmc.tar" "./armhf/$member" >"$stage/${member##*/}"
done
tar -xOf "$stage/hotfix/kmc.tar" ./hotfix/appreg_register_sh_integration.sql |
    sed -e 's|/var/local/kmc/bin/|/var/local/inklab-scriptlets/bin/|g' \
        -e 's|/var/local/kmc/lib/sh_integration_extractor.so|/usr/lib/ccat/inklab_sh_integration.so|g' \
        -e "/^BEGIN;/a\\
DELETE FROM associations WHERE handlerId='com.notmarek.shell_integration.extractor';
" >"$stage/register.sql"
cp tooling/emulator/inklab-counter-dispatch "$stage/counter-dispatch"
cp tooling/emulator/inklab-counter.rules "$stage/99-inklab-counter.rules"
echo "Waiting for $name on USB SSH port $port..."
deadline=$(($(date +%s) + 360))
until guest 'test -f /var/local/appreg.db && test -d /mnt/us/documents && initctl status scanner | grep -q running' </dev/null; do
    [ "$(date +%s)" -lt "$deadline" ] || exit 1
    sleep 3
done
# Confirm SSH is attached to the named QEMU instance before altering its disk.
forward=$(cd "$root" && python3 scripts/eink-qmp.py --machine "$name" hmp 'info usernet')
if ! printf '%s\n' "$forward" | grep -Eq "[[:space:]]$port[[:space:]]+192\.168\.15\.244[[:space:]]+22([[:space:]]|$)"; then
    echo "USB SSH port $port does not match $name." >&2
    exit 1
fi
tar -C "$stage" -cf - sh_integration_launcher sh_integration_extractor.so register.sql counter-dispatch 99-inklab-counter.rules |
guest 'set -eu
    base=/var/local/inklab-scriptlets
    stage=$(mktemp -d)
    trap '"'"'rm -rf "$stage"'"'"' EXIT
    tar -xf - -C "$stage"
    legacy_dispatch=8f24433a2fefac2deb24c4236b27fb542acf5ce36ca668dc608af83e45ddd064
    two_apps_dispatch=d4683dd0136c80fb88172414440ea7d586f264364d60202d9e5ed0b518a87aeb
    if [ -e /var/local/mkk/su ] && ! cmp -s /var/local/mkk/su "$stage/counter-dispatch" &&
       ! echo "$two_apps_dispatch  /var/local/mkk/su" | sha256sum -c - >/dev/null 2>&1 &&
       ! echo "$legacy_dispatch  /var/local/mkk/su" | sha256sum -c - >/dev/null 2>&1; then
        echo "Existing scriptlet helper found. Use a fresh guest." >&2
        exit 1
    fi
    install -d -m 755 "$base" "$base/bin" /var/local/mkk
    if [ ! -e "$base/appreg.before.db" ]; then
        umask 077
        sqlite3 /var/local/appreg.db ".backup $base/appreg.before.db"
    fi
    install -m 755 "$stage/counter-dispatch" /var/local/mkk/su
    install -m 755 "$stage/sh_integration_launcher" "$base/bin/sh_integration_launcher"
    mount -o remount,rw /
    trap '"'"'mount -o remount,ro /; rm -rf "$stage"'"'"' EXIT
    install -m 755 "$stage/sh_integration_extractor.so" /usr/lib/ccat/inklab_sh_integration.so
    install -m 644 "$stage/99-inklab-counter.rules" /etc/udev/rules.d/99-inklab-counter.rules
    mount -o remount,ro /
    trap '"'"'rm -rf "$stage"'"'"' EXIT
    sqlite3 -bail /var/local/appreg.db <"$stage/register.sql"
    udevadm control --reload-rules
    udevadm trigger --action=change --subsystem-match=graphics --sysname-match=fb0
    udevadm trigger --action=change --subsystem-match=input
    udevadm settle --timeout=10
    sync'
if [ "$mode" = --handlers-only ]; then
    echo "Prepared Library handlers on $name. Stop and start a newly provisioned guest."
else
    INKLAB_MACHINE="$name" INKLAB_SSH_PORT="$port" ./tooling/emulator/run-counter.sh --inklab --install-only
    INKLAB_MACHINE="$name" INKLAB_SSH_PORT="$port" ./tooling/emulator/run-counter.sh --inklab --reader --install-only
    echo "Stop and start $name from InkLab, then open Ink Widgets or Ink Reader in Kindle Library."
fi
