#!/bin/sh
# platform: host-agnostic
# spec: tests/ingredients-settled.bats -- the head-status workflow calls the registered decision authority.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/ingredients-settled.sh" "$@"
