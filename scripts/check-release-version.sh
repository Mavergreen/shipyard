#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/registry.tsv -- the shared release gate is available at its established command path.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/check-release-version.sh" "$@"
