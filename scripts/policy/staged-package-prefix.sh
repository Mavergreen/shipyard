#!/bin/sh
# platform: host-agnostic
# spec: tests/linux-shipyard-prefix-test.sh -- stage the identical published prefix used by both paths.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/stage-shipyard-prefix.sh" "$@"
