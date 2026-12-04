#!/bin/sh
# platform: host-agnostic
# spec: tests/versioning-test.sh -- use the native versioning authority for legacy callers.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/versioning.sh" "$@"
