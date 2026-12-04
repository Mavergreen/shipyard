#!/bin/sh
# platform: host-agnostic
# spec: tests/check-ingredient-pins-test.sh -- preserve the public tracked pin gate.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/check-ingredient-pins.sh" "$@"
