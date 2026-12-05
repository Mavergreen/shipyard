#!/bin/sh
# platform: host-agnostic
# spec: tests/cargo-env-test.sh -- use the same pinned native build operation as product scripts.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/cargo-env.sh" --host-build "$@"
