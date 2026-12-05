#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-fetched-source-test.sh -- expose offline archive and consumed source verification through the shared operation.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/verify-fetched-source.sh" "$@"
