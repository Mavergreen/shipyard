#!/bin/sh
# platform: host-agnostic
# spec: tests/source-date-epoch.bats -- call the same timestamp resolver that the package writers call.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/source-date-epoch.sh" "$@"
