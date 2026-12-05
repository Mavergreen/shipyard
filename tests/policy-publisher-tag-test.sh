#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/publisher-retry.sh -- serialize concurrent same-tag publication and close all mutation steps after a refused tag check.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-publisher-tag.XXXXXX");trap 'rm -rf "$w"' EXIT
original=$here/.github/workflows/publish-release.yml
fail() { printf 'FAIL: policy-publisher-tag: %s\n' "$*" >&2;exit 1; }
run() {
 wanted=$1;workflow=$2;name=$3
 status=0
 sh "$here/scripts/policy/workflow/publisher-retry.sh" --contract existing-tag-refused --workflow "$workflow" --out "$w/$name.report" || status=$?
 [ "$status" = "$wanted" ] || { [ ! -f "$w/$name.report" ] || cat "$w/$name.report";fail "$name exit $status, expected $wanted"; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
}
run 0 "$original" actual
awk -F '\t' '$1=="result" && $2=="existing-tag-refused" && $3=="pass" {seen[$4]++}
 END{exit seen["free-tag"]!=1 || seen["tag-refused"]!=1 || seen["helper-checkout-fails"]!=1}' "$w/actual.report" || fail 'the tag gate scenarios were incomplete'
sed 's/shipyard-publish-\${{ inputs.version }}/shipyard-publish-${{ github.run_id }}/' "$original" > "$w/run-id.yml"
run 1 "$w/run-id.yml" run-id
sed 's/queue: max/queue: single/' "$original" > "$w/queue.yml"
run 1 "$w/queue.yml" queue
sed 's/cancel-in-progress: false/cancel-in-progress: true/' "$original" > "$w/cancel.yml"
run 1 "$w/cancel.yml" cancel
sed 's|https://github.com/\$REPO|https://github.com/other/repo|' "$original" > "$w/remote.yml"
run 1 "$w/remote.yml" remote
awk '{print} /name: Refuse an already-taken tag/ {print "        continue-on-error: true"}' "$original" > "$w/ignored.yml"
run 1 "$w/ignored.yml" ignored
awk '{print} /name: Refuse an already-taken tag/ {print "        if: false"}' "$original" > "$w/skipped.yml"
run 1 "$w/skipped.yml" skipped
awk '{print} /id: publish1$/ {print "        if: always()"}' "$original" > "$w/bypass.yml"
run 1 "$w/bypass.yml" bypass
sed 's/if: steps.publish2.outcome/if: always() || steps.publish2.outcome/' "$original" > "$w/retry.yml"
run 1 "$w/retry.yml" retry
sed "s/if: failure() .*/if: always()/" "$original" > "$w/cleanup.yml"
run 1 "$w/cleanup.yml" cleanup
sed 's/tag_name: .*/tag_name: other-tag/' "$original" > "$w/tag.yml"
run 1 "$w/tag.yml" tag
printf 'PASS: policy-publisher-tag\n'
