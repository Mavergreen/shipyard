#!/bin/sh
# platform: host-agnostic
# spec: tests/cut-release.bats -- the established cut-release command calls the registered dispatch operation.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/cut-release.sh" "$@"
