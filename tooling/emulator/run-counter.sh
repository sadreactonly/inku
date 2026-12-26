#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH:$HOME/development/flutter/bin"
target=standalone
if [ "${1:-}" = --inklab ]; then
    target=inklab
    shift
fi
root="$PWD/build/eink-emulator"
ssh_port=2222
machine=pw6
if [ "$target" = inklab ]; then
    inklab_root=${INKLAB_ROOT:-"$PWD/../inklab"}
    if [ ! -r "$inklab_root/local/backend" ]; then
        echo 'Select a backend in InkLab, or set INKLAB_ROOT to its project directory.' >&2
        exit 1
    fi
    root=$(cat "$inklab_root/local/backend")
    ssh_port=${INKLAB_SSH_PORT:-2222}
    machine=${INKLAB_MACHINE:-}
    if [ -z "$machine" ]; then
        for socket in "$root"/machines/*/*.serial.sock; do
            [ -S "$socket" ] || continue
            candidate=$(basename "$(dirname "$socket")")
            [ -S "$root/machines/$candidate/$candidate.qmp.sock" ] || continue
            if [ -n "$machine" ]; then
                echo 'Set INKLAB_MACHINE and INKLAB_SSH_PORT to select a running reader.' >&2
                exit 1
            fi
            machine=$candidate
        done
    fi
    machine=${machine:-pw6}
    if [ ! -S "$root/machines/$machine/$machine.serial.sock" ]; then
        echo "Start $machine in InkLab Device Hub before running an ink_ui app." >&2
        exit 1
    fi
fi
if [ ! -f "$root/machines/$machine/machine.json" ]; then
    echo "Create the pw6 guest first. See tooling/simulator/README.md." >&2
    exit 1
fi
guest() {
    ssh -F /dev/null -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=5 \
        -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$root/build/$machine-hosts" \
        -i "$root/build/ssh/id_ed25519" -p "$ssh_port" root@127.0.0.1 "$@"
}
if [ "$target" = standalone ] && [ ! -S "$root/machines/$machine/$machine.serial.sock" ]; then
    echo "Booting Paperwhite 6..."
    nohup ./tooling/emulator/paperwhite.sh </dev/null >build/pw6-window.log 2>&1 &
    boot=$!
fi
install_only=0
skip_build=0
app=ui
package=InkWidgets
project=
while [ "$#" -gt 0 ]; do
    case "$1" in
        --install-only) install_only=1 ;;
        --reader) app=reader; package=InkReader ;;
        --no-build) skip_build=1 ;;
        --project)
            [ "$#" -ge 3 ] || { echo '--project needs a directory and name.' >&2; exit 2; }
            project=$2
            case "$3" in ''|*[!a-z0-9_]*) echo 'Invalid project name.' >&2; exit 2 ;; esac
            app="project-$3"
            package="InkUI_$3"
            shift 2
            ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done
if [ -n "$project" ]; then
    archive="$project/build/$package.zip"
    if [ "$skip_build" = 0 ]; then sh build.sh project "$project" "${app#project-}"; fi
else
    archive="build/$package.zip"
    if [ "$skip_build" = 0 ]; then sh build.sh "$app"; fi
fi
if [ "$install_only" = 1 ]; then
    echo "Waiting for Kindle storage..."
    ready='mount | grep -q " /mnt/us " && test -d /mnt/us/documents'
else
    echo "Waiting for Kindle Home..."
    ready='test -e /dev/fb0 && test -d /mnt/us/documents && test -n "$(lipc-get-prop com.lab126.appmgrd activeApp)"'
fi
deadline=$(($(date +%s) + 360))
until guest "$ready" </dev/null 2>build/pw6-connect.log; do
    if [ "$(date +%s)" -ge "$deadline" ] || { [ -n "${boot:-}" ] && ! kill -0 "$boot" 2>/dev/null; }; then
        cat build/pw6-connect.log >&2
        echo 'Paperwhite unavailable. Check build/pw6-window.log and the pw6 serial socket.' >&2
        exit 1
    fi
    sleep 3
done
echo "Installing $archive..."
checksum=$(shasum -a 256 "$archive")
digest=${checksum%% *}
guest "set -e
    zip=\$(mktemp /tmp/ink-package.XXXXXX)
    trap 'rm -f \"\$zip\"' EXIT
    cat >\"\$zip\"
    echo '$digest  '\"\$zip\" | sha256sum -c -
    cd /mnt/us
    unzip -oq \"\$zip\"" <"$archive"
if [ "$install_only" = 1 ]; then
    exit 0
fi
echo "Running ink_ui. Tap the top-right close button to return to Kindle."
guest -T "sh -s -- '$package' 'ink-$app'" <<'GUEST'
set -e
cd /mnt/us
rc=0
sh "documents/$1.sh" || rc=$?
if [ "$rc" -eq 75 ]; then exit "$rc"; fi
DISPLAY=:0 xrefresh || true
cat "$2/result.txt"
exit "$rc"
GUEST
