#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/publisher-retry.sh -- bind the production version recheck to the same target as every release attempt.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-publisher-version.XXXXXX");trap 'rm -rf "$w"' EXIT
original=$here/.github/workflows/publish-release.yml
fail() { printf 'FAIL: policy-publisher-version: %s\n' "$*" >&2;exit 1; }
run() {
 wanted=$1;workflow=$2;name=$3
 status=0
 sh "$here/scripts/policy/workflow/publisher-retry.sh" --contract version-rechecked --workflow "$workflow" --out "$w/$name.report" || status=$?
 [ "$status" = "$wanted" ] || { [ ! -f "$w/$name.report" ] || cat "$w/$name.report";fail "$name exit $status, expected $wanted"; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
}
run 0 "$original" actual
awk -F '\t' '$1=="result" && $2=="version-rechecked" && $3=="pass" {seen[$4]++}
 END{exit seen["verified-version"]!=1 || seen["version-check-fails"]!=1 || seen["target-checkout-fails"]!=1 || seen["helper-checkout-fails"]!=1}' "$w/actual.report" || fail 'source-bound version scenarios were incomplete'
awk '/path: \.caller$/ {print "          sparse-checkout: README.md"} {print}' "$original" > "$w/sparse.yml"
run 1 "$w/sparse.yml" sparse
sed 's/--publishing yes/--publishing no/' "$original" > "$w/smoke.yml"
run 1 "$w/smoke.yml" smoke
sed 's/--notes-file "dist\//--notes-file "other\//' "$original" > "$w/wrong-notes.yml"
run 1 "$w/wrong-notes.yml" wrong-notes
sed 's/target_commitish: .*/target_commitish: ${{ github.sha }}/' "$original" > "$w/wrong-target.yml"
run 1 "$w/wrong-target.yml" wrong-target
sed 's/repository: Mavergreen\/shipyard/repository: unrelated\/shipyard/' "$original" > "$w/wrong-helper.yml"
run 1 "$w/wrong-helper.yml" wrong-helper
sed 's|body_path: dist/|body_path: dis t/|' "$original" > "$w/wrong-body.yml"
run 1 "$w/wrong-body.yml" wrong-body
awk '{print} /--notes-file .*dist/ {print "";print "          true"}' "$original" > "$w/masked.yml"
run 1 "$w/masked.yml" masked
awk '{print} /name: The version follows/ {print "        continue-on-error: true"}' "$original" > "$w/ignored.yml"
run 1 "$w/ignored.yml" ignored
awk '{print} /id: publish1$/ {print "        if: always()"}' "$original" > "$w/bypass.yml"
run 1 "$w/bypass.yml" bypass
printf 'PASS: policy-publisher-version\n'
