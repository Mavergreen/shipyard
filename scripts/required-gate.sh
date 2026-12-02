#!/bin/sh
# platform: host-agnostic
#   usage: NEEDS_JSON='<toJSON(needs)>' required-gate.sh
#          Exit 0 for success/skipped; 1 names failed dependencies; 2 means invalid or empty input.
# spec: tests/required-gate.bats and tests/required-gate-native-test.sh -- the same native gate runs locally and in CI; duplicate JSON keys cannot erase a failure.
set -eu
LC_ALL=C;export LC_ALL
[ $# = 0 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/required-gate.XXXXXX");trap 'rm -rf "$w"' EXIT
printf '%s' "${NEEDS_JSON:-}" > "$w/input"
if ! sh "$SELF/policy/structured/read.sh" read-json "$w/input" --out "$w/model" > "$w/read.out" 2> "$w/read.error";then
 printf '::error::required-gate: NEEDS_JSON is not supported valid JSON\n'
 cat "$w/read.error" >&2
 exit 2
fi
awk -f "$SELF/policy/structured/validate.awk" "$w/model" || exit 2
awk -f "$SELF/policy/required-gate-library.awk" -f "$SELF/policy/required-gate-runtime.awk" "$w/model"
