#!/bin/sh
# platform: host-agnostic
# spec: tests/linux-prerequisites-test.sh -- run the same inventory and provisioner as install@v1.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/linux-prerequisites.sh" "$@"
