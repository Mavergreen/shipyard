#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-attention-report-test.sh -- bind the native review report to exact Fleet bytes without an operation adapter.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
case $# in 3|5);;*)exit 2;;esac
[ "$2" = --repo ] || exit 2
finding=reply-draft
if [ "$#" = 5 ];then [ "$4:$5" = --finding:renovate-diagnosis ] || exit 2;finding=$5;fi
policy_sha=$1
repository=$(printf '%s\n' "$3" | awk -v github_repository_query=name -f "$SELF/github-repository.awk") || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/attention-report.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/input"
sh "$SELF/structured/read.sh" read-json "$w/input" --out "$w/model" || exit 2
awk -f "$SELF/structured/validate.awk" "$w/model" || exit 2
sh "$SELF/structured/bind-source.sh" "$w/model" "$w/input" json || exit 2
shasum -a 256 < "$w/input" > "$w/hash"
read -r input_sha rest < "$w/hash"
rc=0
awk -v repository="$repository" -v finding="$finding" -v input_sha="$input_sha" -v policy_sha="$policy_sha" -f "$SELF/attention-report.awk" "$w/model" > "$w/result" || rc=$?
[ -s "$w/result" ] || exit 2
sh "$SELF/format.sh" validate "$w/result" || exit 2
cat "$w/result"
exit "$rc"
