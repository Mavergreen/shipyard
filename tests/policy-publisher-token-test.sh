#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/publisher-retry.sh -- each native publication attempt declares the job's own GitHub token.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-publisher-token.XXXXXX");trap 'rm -rf "$w"' EXIT
original=$here/.github/workflows/publish-release.yml
fail() { printf 'FAIL: policy-publisher-token: %s\n' "$*" >&2;exit 1; }
run() {
 wanted=$1;workflow=$2;name=$3
 status=0
 sh "$here/scripts/policy/workflow/publisher-retry.sh" --contract release-token-scoped-tag --workflow "$workflow" --out "$w/$name.report" || status=$?
 [ "$status" = "$wanted" ] || { [ ! -f "$w/$name.report" ] || cat "$w/$name.report";fail "$name exit $status, expected $wanted"; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
}
run 0 "$original" actual
awk -F '\t' '$1=="result" && $2=="release-token-scoped-tag" && $3=="pass" {n++} END{exit n!=3}' "$w/actual.report" || fail 'release attempts were not all measured'
sed '/^[[:space:]]*token:.*github.token/d' "$original" > "$w/implicit.yml"
run 1 "$w/implicit.yml" implicit
sed '/name: Publish (attempt 2)/,$s/token:.*github.token.*/token: ${{ secrets.PERSONAL_TOKEN }}/' "$original" > "$w/personal.yml"
run 1 "$w/personal.yml" personal
sed 's/contents: write/contents: read/' "$original" > "$w/read-only.yml"
run 1 "$w/read-only.yml" read-only
sed '/persist-credentials:/d' "$original" > "$w/persisted.yml"
run 1 "$w/persisted.yml" persisted
printf 'PASS: policy-publisher-token\n'
