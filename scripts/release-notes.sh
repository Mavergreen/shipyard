#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/registry.tsv -- the registered release-note renderer serves the established command.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec sh "$SELF/policy/rules/release-notes.sh" "$@"
