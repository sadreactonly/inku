#!/bin/sh
set -eu
exec /bin/sh "$(dirname "$0")/tooling/cli/build.sh" "$@"
