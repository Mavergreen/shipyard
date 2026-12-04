#!/bin/sh
# platform: host-agnostic
# spec: tests/cargo-env-test.sh -- exercise the same target-scoped environment that CI uses.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/cargo-env.sh" "$@"
