#!/bin/sh
set -eu
sdk=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
# Preserve the original guest target for older projects and IDE tasks.
if [ "$#" = 1 ] && [ "$1" = run ]; then set -- run -d inklab; fi
exec "$sdk/bin/inku" "$@"
