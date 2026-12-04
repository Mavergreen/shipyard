#!/bin/sh
# platform: host-agnostic
# spec: tests/pkg-read-test.sh -- preserve the public entry point for the portable package reader.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd -P)"
exec /bin/sh "$SELF/policy/rules/pkg-read.sh" "$@"
