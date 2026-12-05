#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-pull-check-report-test.sh -- check complete supplied Fleet evidence using the native structured reader.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
[ "$#" = 11 ] && [ "$2:$4:$6:$8:${10}" = --repo:--pull-request:--expected-head:--expected-base:--check-context ] || exit 2
repository=$(printf '%s\n' "$3" | awk -v github_repository_query=name -f "$SELF/github-repository.awk") || exit 2
case "$5" in ''|0*|*[!0-9]*)exit 2;;esac
case "$7:$9" in *[!0-9a-f:]*)exit 2;;esac
[ "${#7}" = 40 ] && [ "${#9}" = 40 ] && [ -n "${11}" ] || exit 2
encoded_context=$(printf '%s' "${11}" | sh "$SELF/format.sh" encode) || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/pull-check-report.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/input"
sh "$SELF/structured/read.sh" read-json "$w/input" --out "$w/model" || exit 2
awk -f "$SELF/structured/validate.awk" "$w/model" || exit 2
sh "$SELF/structured/bind-source.sh" "$w/model" "$w/input" json || exit 2
shasum -a 256 < "$w/input" > "$w/hash"
read -r input_sha rest < "$w/hash"
rc=0
CHECK_REPORT_CONTEXT=$encoded_context awk -v repository="$repository" -v pull="$5" -v head="$7" -v base="$9" \
 -v input_sha="$input_sha" -v policy_sha="$1" -f "$SELF/pull-check-report.awk" "$w/model" > "$w/report" || rc=$?
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
exit "$rc"
