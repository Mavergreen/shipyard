#!/bin/sh
# platform: host-agnostic
#   usage: run-strict-host-tests.sh --root ROOT
# spec: tests/run-repo-tests-test.sh -- run the same strict host suite as the shared Linux gate.
set -eu
[ "$#" = 2 ] && [ "$1" = --root ] && [ -d "$2" ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
CDPATH='' cd "$2"
exec sh "$SELF/run-repo-tests.sh" --strict-host
