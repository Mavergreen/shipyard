#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-modern-smoke-source-test.sh -- preserve the modern Mac smoke source check entry point.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/package-smoke-source.sh" "$@"
