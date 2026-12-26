#!/bin/sh
set -eu
exec /bin/sh "$(dirname "$0")/tooling/simulator/simulate.sh" "$@"
