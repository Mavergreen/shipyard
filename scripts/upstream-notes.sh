#!/bin/sh
# platform: host-agnostic
# spec: tests/upstream-notes-test.sh -- preserve the legacy public entry point and its warn-only mode.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
case "${1:-}" in
  --verify-fixture)shift;exec sh "$SELF/policy/upstream-notes-fixture.sh" "$@";;
  --verify-link)shift;exec sh "$SELF/policy/upstream-notes-link.sh" "$@";;
esac
exec sh "$SELF/policy/rules/upstream-notes.sh" "$@"
