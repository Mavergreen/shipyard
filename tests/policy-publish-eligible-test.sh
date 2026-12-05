#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/publish-eligible.md and scripts/policy/explain/smoke-only-publishing.md -- exercise the real trigger and one reviewed decision across shipping and feedback cases.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-publish-eligible.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
entry=.github/workflows/release.yml
workflow=$r/$entry
cat > "$w/workflow" <<'YAML'
on:
  push:
    branches: [main]
  pull_request:
  workflow_dispatch:
jobs:
  version:
    runs-on: ubuntu-latest
    outputs:
      publish: ${{ steps.ver.outputs.publish }}
    steps:
      - id: ver
        run: echo "publish=no" >> "$GITHUB_OUTPUT"
  smoke:
    needs: version
    if: ${{ needs.version.outputs.publish == 'yes' && (github.event_name == 'workflow_dispatch' || github.event_name == 'push' && github.ref == 'refs/heads/main') }}
    runs-on: macos-latest
    steps: [{run: smoke}]
  sign:
    needs: version
    if: ${{ needs.version.outputs.publish == 'yes' && (github.event_name == 'workflow_dispatch' || github.event_name == 'push' && github.ref == 'refs/heads/main') }}
    runs-on: ubuntu-latest
    steps: [{run: sign}]
  publish:
    needs: [version, smoke, sign]
    if: ${{ needs.version.outputs.publish == 'yes' && (github.event_name == 'workflow_dispatch' || github.event_name == 'push' && github.ref == 'refs/heads/main') }}
    runs-on: ubuntu-latest
    steps: [{run: publish}]
YAML
cp "$w/workflow" "$workflow"
printf 'These fixture operations identify the reviewed version, smoke, signing and publisher roles.\n' > "$r/review.txt"
printf '{".github/workflows/release.yml":"release.contracts.tsv"}\n' > "$r/graph-contracts.json"
write_contract() {
 sha=$(shasum -a 256 < "$workflow" | cut -c1-64)
 {
  printf 'schema\tshipyard-workflow-contracts/v1\nidentity\tsource-path\t%s\nidentity\tsource-sha256\t%s\n' "$entry" "$sha"
  printf 'operation\tversion\t0\tversion\treviewed-product\noperation\tsmoke\t0\tmodern-smoke\treviewed-product\n'
  printf 'operation\tsign\t0\tsign\treviewed-product\noperation\tpublish\t0\tpublish\treviewed-product\nend\t6\n'
 } > "$r/release.contracts.tsv"
 sha=$(shasum -a 256 < "$r/release.contracts.tsv" | cut -c1-64)
 printf 'release.contracts.tsv\t%s\tproduct-specific\tclassifies fixture roles\treview.txt\twhen workflow changes\t-\t-\n' "$sha" > "$r/compatibility-decisions.tsv"
 git -C "$r" add -A
}
cat > "$w/cases" <<'ROWS'
main-shipping push refs/heads/main yes false
main-idle push refs/heads/main no false
branch-push push refs/heads/topic yes false
tag-push push refs/tags/v1.0.0 yes false
private-pr pull_request refs/pull/2/merge yes false
fork-pr pull_request refs/pull/3/merge yes true
privileged-pr pull_request_target refs/heads/main yes true
scheduled schedule refs/heads/main yes false
release-dispatch workflow_dispatch refs/heads/main yes false
other-ref-dispatch workflow_dispatch refs/heads/topic yes false
idle-dispatch workflow_dispatch refs/heads/main no false
ROWS
contexts() {
 awk '
 BEGIN {print "{\"cases\":["}
 {
  if(NR>1)printf ",\n"
  printf "{\"name\":\"%s\",\"context\":{\"github\":{\"event_name\":\"%s\",\"ref\":\"%s\",",$1,$2,$3
  printf "\"base_ref\":\"main\",\"event\":{\"pull_request\":{\"head\":{\"repo\":{\"fork\":%s}}}}}},",$5
  printf "\"cancelled\":false,\"outcomes\":{\"root/version\":\"success\",\"root/smoke\":\"success\",\"root/sign\":\"success\",\"root/publish\":\"success\"},"
  printf "\"step_outcomes\":{\"root/version\":[\"success\"],\"root/smoke\":[\"success\"],\"root/sign\":[\"success\"],\"root/publish\":[\"success\"]},"
  printf "\"step_outputs\":{\"root/version\":{\"ver\":{\"publish\":\"%s\"}}}}",$4
 }
 END {print "\n]}"}
 ' "$1" > "$w/contexts"
}
run() {
 want=$1;name=$2
 write_contract
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" closure --root "$r" --snapshot "$w/$name.snapshot" --entry "$entry" --out "$w/$name.closure"
 rc=0
 sh "$here/scripts/policy/workflow/model.sh" graph --root "$r" --snapshot "$w/$name.snapshot" --entry "$entry" --closure "$w/$name.closure" --contexts "$w/contexts" --scope publish-eligible --contracts graph-contracts.json --out "$w/$name.report" > "$w/out" 2> "$w/err" || rc=$?
 if [ "$rc" != "$want" ];then cat "$w/err";echo "FAIL: $name got $rc expected $want";exit 1;fi
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else grep -q '^end' "$w/$name.report";fi
}
verdict() {
 awk -F '\t' -v id="$2" -v event="$3" -v want="$4" '$1=="verdict" && $2==id && $3==event && $5==want {n++} END{exit !n}' "$w/$1.report"
}
contexts "$w/cases"
run 0 healthy
verdict healthy publish-eligible other-ref-dispatch pass
verdict healthy publish-eligible fork-pr pass
verdict healthy smoke-only-publishing main-idle pass
awk '/^  publish:$/ {found=1} found && /    if:/ {print "    if: always()";next} {print}' "$w/workflow" > "$workflow"
run 1 bypass-publisher
verdict bypass-publisher publish-eligible fork-pr fail
awk '/^  smoke:$/ {found=1} /^  sign:$/ {found=0} found && /    if:/ {print "    if: success()";next} {print}' "$w/workflow" > "$workflow"
run 1 premature-smoke
verdict premature-smoke smoke-only-publishing main-idle fail
awk '{print} /      - id: ver$/ {print "        if: false"}' "$w/workflow" > "$workflow"
run 1 skipped-version
verdict skipped-version publish-eligible main-shipping fail
awk '{print} /  pull_request:$/ {print "    paths: [src/**]"}' "$w/workflow" > "$workflow"
run 2 unproven-trigger-paths
cp "$w/workflow" "$workflow"
sed '/^fork-pr /d' "$w/cases" > "$w/partial"
contexts "$w/partial"
run 2 omitted-fork-pr
printf 'PASS: policy-publish-eligible\n'
