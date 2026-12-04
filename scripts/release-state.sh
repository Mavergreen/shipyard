#!/bin/sh
# platform: host-agnostic
# usage: release-state.sh [--root DIR] [--ref REV] [--render]
# spec: scripts/policy/registry.tsv -- release-state callers share the registered rendering and digest authority.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/release-state.sh" "$@"
