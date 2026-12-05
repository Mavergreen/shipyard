#!/bin/sh
# platform: host-agnostic
# spec: tests/upstream-notes-test.sh -- preserve the legacy public entry point and its warn-only mode.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
if [ "${1:-}" = --verify-fixture ];then
  shift
  exec sh "$SELF/policy/upstream-notes-fixture.sh" "$@"
fi
exec sh "$SELF/policy/rules/upstream-notes.sh" "$@"
