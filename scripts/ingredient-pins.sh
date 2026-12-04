#!/bin/sh
# platform: host-agnostic
# spec: tests/ingredient-pins-test.sh -- preserve the public pin selector and use the native workflow reader.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/ingredient-pins.sh" "$@"
