#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-check-coverage-test.sh -- coverage of configured contexts is distinct from trusted producer behavior.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
[ $# = 0 ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/check-coverage.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/input"
sh "$SELF/structured/read.sh" read-json "$w/input" --out "$w/model" || exit 2
shasum -a 256 < "$w/input" > "$w/hash"
read -r input_sha rest < "$w/hash"
rc=0
awk -v input_sha="$input_sha" -f "$SELF/check-coverage.awk" "$w/model" > "$w/result" || rc=$?
case "$rc" in 0|1)cat "$w/result";;*)exit 2;;esac
exit "$rc"
