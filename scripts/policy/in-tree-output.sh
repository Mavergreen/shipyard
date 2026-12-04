#!/bin/sh
# platform: host-agnostic
# spec: tests/assert-tree-clean-test.sh -- use the shared pre-build and post-build assertion.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/assert-tree-clean.sh" "$@"
