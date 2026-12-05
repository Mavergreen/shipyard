#!/bin/sh
# platform: host-agnostic
# spec: tests/check-family-conventions-8-test.sh -- read the authored smoke and publisher conditions from the native YAML model.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" -eq 1 ] && [ -f "$1" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/legacy-smoke-gate.XXXXXX")
trap 'rm -rf "$w"' EXIT
sh "$SELF/model.sh" read "$1" --out "$w/model"
sh "$SELF/../structured/bind-source.sh" "$w/model" "$1" yaml
awk -f "$SELF/legacy-smoke-gate.awk" "$w/model"
