#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/registry.tsv -- the registered release-note renderer serves the established command.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
if [ "${1:-}" = --readme-pointer ];then
  [ "$#" = 1 ] || exit 2
  exec sh "$SELF/policy/rules/release-notes-readme.sh" --pointer
fi
exec sh "$SELF/policy/rules/release-notes.sh" "$@"
