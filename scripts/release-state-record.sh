#!/bin/sh
# platform: host-agnostic
# spec: tests/release-state-record-test.sh -- use the native release-state writer.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/release-state-record.sh" "$@"
