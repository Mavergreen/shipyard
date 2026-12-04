#!/bin/sh
# platform: host-agnostic
# spec: tests/shell-portability-test.sh -- use the same older-host shell lint as the family gate.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/check-shell-portability.sh" "$@"
