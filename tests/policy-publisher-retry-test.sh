#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/publisher-retry.sh -- check the actual publisher against early success, failed uploads and failed intermediate cleanup.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-publisher-retry.XXXXXX");trap 'rm -rf "$w"' EXIT
original=$here/.github/workflows/publish-release.yml
fail() { printf 'FAIL: policy-publisher-retry: %s\n' "$*" >&2;exit 1; }
run() {
 wanted=$1;workflow=$2;name=$3
 status=0
 sh "$here/scripts/policy/workflow/publisher-retry.sh" --workflow "$workflow" --out "$w/$name.report" > "$w/command" 2>&1 || status=$?
 [ "$status" = "$wanted" ] || { cat "$w/command";[ ! -f "$w/$name.report" ] || cat "$w/$name.report";fail "$name exit $status, expected $wanted"; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
}
run 0 "$original" actual
awk -F '\t' '
 $1=="result" && $2=="publish-retry-cleanup" && $3=="pass" {
  if($4=="first-cleanup-fails")first++
  if($4=="second-cleanup-fails")second++
  if($4=="all-attempts-fail")all++
  total++
 }
 END{exit total!=7 || first!=1 || second!=1 || all!=1}' "$w/actual.report" || fail 'canonical publisher lacks complete retry scenarios'

sed 's/^  publish:/  publish-release:/' "$original" > "$w/renamed.yml"
run 0 "$w/renamed.yml" renamed

sed '/failure() .*steps.publish1.outcome/s/steps.publish1.outcome/steps.publish3.outcome/' "$original" > "$w/last-attempt.yml"
run 1 "$w/last-attempt.yml" last-attempt
awk -F '\t' '$1=="result" && $2=="publish-retry-cleanup" && $3=="fail" && $4=="first-cleanup-fails" {found=1} END{exit !found}' "$w/last-attempt.report" || fail 'last-attempt guard hid the first intermediate failure'

sed 's|delete-draft-release.sh "\$REPO" "\$VER"|delete-draft-release.sh "$REPO" unrelated|' "$original" > "$w/wrong-tag.yml"
run 1 "$w/wrong-tag.yml" wrong-tag
sed '/name: Publish (attempt 2)/,$s/tag_name: .*/tag_name: unrelated/' "$original" > "$w/retag.yml"
run 1 "$w/retag.yml" retag
printf '::: truncated YAML\n' > "$w/malformed.yml"
run 2 "$w/malformed.yml" malformed
printf 'PASS: policy-publisher-retry\n'
