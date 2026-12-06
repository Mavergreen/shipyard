#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-renovate-preset-test.sh -- direct inherited values come from the trusted shared preset.
set -eu
[ "$#" = 1 ] && [ -f "$1" ] && [ ! -L "$1" ] && [ -r "$1" ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
LC_ALL=C; export LC_ALL
local_model=$1
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-preset-repeat.XXXXXX")
trap 'rm -rf "$w"' EXIT
preset_model=/dev/null
selector_status=0
awk -F '\t' '
  $1=="scalar" && $2~/^[$]\/extends\/[0-9]+$/ && $3=="string" &&
    $4=="github>Mavergreen/shipyard" {found=1}
  END {exit !found}
' "$local_model" || selector_status=$?
case "$selector_status" in
  0)
    preset=$SELF/../../default.json
    preset_model=$w/preset
    sh "$SELF/structured/read.sh" read-json "$preset" --out "$preset_model" || exit 2
    sh "$SELF/structured/bind-source.sh" "$preset_model" "$preset" json || exit 2
    awk -F '\t' '$1=="map" && $2=="$" {root++} END {exit root!=1}' "$preset_model" || exit 2
    ;;
  1) ;;
  *) exit 2 ;;
esac
awk -f "$SELF/renovate-preset-repeat.awk" "$preset_model" "$local_model"
