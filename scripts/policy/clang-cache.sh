#!/bin/sh
# platform: host-agnostic
# spec: tests/fetch_clang22.bats -- call the shared pinned compiler cache operation.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/fetch_clang22.sh" "$@"
