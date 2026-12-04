#!/bin/sh
# platform: host-agnostic
# spec: tests/shipyard-scaffold-test.sh -- keep the public scaffold launcher for native generation, inspection and staging callers.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/scaffold-render.sh" "$@"
