#!/bin/sh
# platform: host-agnostic
# spec: tests/check-host-tools-test.sh -- use the same declaration and tool audit as the family gate.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/check-host-tools.sh" "$@"
