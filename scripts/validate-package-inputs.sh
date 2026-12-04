#!/bin/sh
# platform: host-agnostic
# spec: tests/package-inputs-test.sh -- validate originals before staging or reuse.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
exec sh "$SELF/policy/package-inputs.sh" "$@"
