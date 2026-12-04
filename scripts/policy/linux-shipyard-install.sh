#!/bin/sh
# platform: host-agnostic
# spec: tests/linux-shipyard-prefix-test.sh -- select and stage the system or per-user install prefix.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
exec sh "$SELF/install-shipyard-prefix.sh" "$@"
