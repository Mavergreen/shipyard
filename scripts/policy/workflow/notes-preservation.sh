#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-notes-transfer-test.sh -- bind supported intervening steps to the current tracked shared helper bytes.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 7 ] || exit 2
mode=$1;root=$2;snapshot=$3;model=$4
generator=$5;upload=$6;notes=$7
case "$mode" in appcast|transfer);;*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/notes-preservation.XXXXXX")
trap 'rm -rf "$w"' EXIT
: > "$w/known"
for helper in gen_appcast.sh sign_and_appcast.sh assert_appcast_upgradeable.sh artifact-facts.sh check-artifact-conformance.sh assert-tree-clean.sh; do
  if sh "$SELF/../freeze-input.sh" "$root" "$snapshot" "scripts/$helper" "$w/$helper" 2>/dev/null &&
     cmp -s "$w/$helper" "$SELF/../../$helper"; then
    printf '%s\n' "$helper" >> "$w/known"
  fi
done
LC_ALL=C awk -v mode="$mode" -v generator="$generator" -v upload="$upload" -v notes="$notes" \
  -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" \
  -f "$SELF/notes-preservation.awk" "$w/known" "$model"
