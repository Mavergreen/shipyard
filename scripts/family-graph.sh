#!/bin/sh
# platform: host-agnostic
# spec: tests/family-graph.bats -- the public graph command runs the registered graph authority.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/family-graph.sh" "$@"
