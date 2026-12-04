#!/bin/sh
# platform: host-agnostic
# spec: tests/fetch_stevedore.bats -- use the real pinned packager lookup and cache.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/fetch_stevedore.sh" "$@"
