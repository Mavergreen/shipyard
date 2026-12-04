#!/bin/sh
# platform: host-agnostic
# spec: tests/resolve-version-test.sh -- resolve the build version through the native operation.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/resolve-version.sh" "$@"
