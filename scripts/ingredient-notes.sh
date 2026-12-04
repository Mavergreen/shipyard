#!/bin/sh
# platform: host-agnostic
# spec: tests/ingredient-notes-test.sh -- use the native ingredient-note renderer.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/ingredient-notes.sh" "$@"
