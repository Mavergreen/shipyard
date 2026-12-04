#!/bin/sh
# platform: host-agnostic
# spec: tests/release-mode-test.sh -- use the same native mode reader for planning and builds.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/release-mode.sh" "$@"
