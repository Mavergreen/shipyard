#!/bin/sh
# platform: host-agnostic
# spec: tests/self-upstream-version-test.sh -- preserve the public self-upstream version entry point.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/self-upstream-version.sh" "$@"
