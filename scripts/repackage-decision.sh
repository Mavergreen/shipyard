#!/bin/sh
# platform: host-agnostic
# spec: tests/repackage-decision-test.sh -- use the shared native upstream-ownership decision.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/repackage-decision.sh" "$@"
