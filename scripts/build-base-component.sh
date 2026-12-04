#!/bin/sh
# platform: host-agnostic
# spec: tests/base-component-test.sh -- preserve the existing entry point for the shared policy operation.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec /bin/sh "$SELF/policy/rules/build-base-component.sh" "$@"
