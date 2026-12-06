#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/pr-build-required.md -- real observed PR step proof uses the exact verified workflow source and attempt.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
policy=$scripts/policy
# spec: scripts/policy/registry.tsv -- the public list names the direct supplied build scope.
sh "$scripts/policy-check.sh" --list | awk -F '\t' '
 $1=="pr-build-required" && $2=="implemented" && $3=="observed-renovate-pr-direct-shared-cmake-step" {found++}
 END{exit found!=1}
'
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-pr-build.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/workflow.yml" <<'YAML'
name: Release
on:
  pull_request:
    branches: [main]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Build the product
        run: |
          shipyard-cmake --preset cross
          shipyard-cmake --build --preset cross
YAML
cat > "$w/report.in" <<'JSON'
{
 "schema":"fleet/v1","command":"preflight","generated":"2026-12-05T16:55:48Z","execution_authority":"none",
 "repository":"Mavergreen/tailscale","repository_id":12341234,"pull_number":69,"context":"build",
 "pull_request_author":"renovate[bot]","pull_request_author_type":"Bot",
 "head_revision":"c03ea87d57131f2dfc28364cbe678a063b3da6d9",
 "base_revision":"1ea5b3345e879e1d1a85b6c1d103d31ca9c9591c",
 "test_merge":"180e4fd4e697bb43e42c6b726bcd46e1cee15728",
 "state":"observed-applicable-job","reason":"bound-current-pull-workflow-job",
 "jobs":[{"context":"build","app_id":15368,"check_id":144874360834,"check_suite_id":127869289639,
  "run_id":47283395115,"run_attempt":1,"job_id":144874360834,
  "workflow":".github/workflows/release.yml","workflow_sha256":"WORKFLOW_SHA"}],
 "attempt_evidence":{"referenced_workflows":[],"steps":[
  {"name":"Set up job","number":7,"status":"completed","conclusion":"success"},
  {"name":"Build the product","number":8,"status":"completed","conclusion":"failure"}],
  "job_status":"completed","job_conclusion":"failure"}
}
JSON
render() {
 shasum -a 256 < "$1" > "$w/hash"
 read -r digest rest < "$w/hash"
 sed "s/WORKFLOW_SHA/$digest/" "$w/report.in" > "$w/report.json"
}
run() {
 sh "$policy/remote.sh" pull-build-report --repo Mavergreen/tailscale --pull-request 69 \
  --expected-head c03ea87d57131f2dfc28364cbe678a063b3da6d9 \
  --expected-base 1ea5b3345e879e1d1a85b6c1d103d31ca9c9591c --check-context build \
  --workflow-source "$1" --build-step 'Build the product'
}
render "$w/workflow.yml"
run "$w/workflow.yml" < "$w/report.json" > "$w/out"
sh "$policy/format.sh" validate "$w/out"
awk -F '\t' '
 $1=="result" && $2=="pr-build-required" && $3=="pass" && $4=="https://github.com/Mavergreen/tailscale/pull/69" &&
 $5~/step=Build the product/ && $5~/number=8/ && $5~/conclusion=failure/ {n++} END{exit n!=1}
' "$w/out"
for change in replaced-source no-build-command push-only wrong-author skipped-step duplicate-step conflicting-step-number invalid-step-number;
do
 cp "$w/workflow.yml" "$w/candidate"
 render "$w/workflow.yml"
 case "$change" in
  replaced-source) printf '\n# changed source\n' >> "$w/candidate";;
  no-build-command)
   sed 's/shipyard-cmake --build/echo shipyard-cmake --build/' "$w/workflow.yml" > "$w/candidate"
   render "$w/candidate";;
  push-only) sed 's/  pull_request:/  push:/' "$w/workflow.yml" > "$w/candidate";render "$w/candidate";;
  wrong-author) sed 's/"pull_request_author":"renovate\[bot\]"/"pull_request_author":"contributor"/' "$w/report.json" > "$w/replacement";mv "$w/replacement" "$w/report.json";;
  skipped-step) sed 's/"conclusion":"failure"/"conclusion":"skipped"/' "$w/report.json" > "$w/replacement";mv "$w/replacement" "$w/report.json";;
  duplicate-step)
   sed 's/{"name":"Build the product","number":8,"status":"completed","conclusion":"failure"}/&, &/' "$w/report.json" > "$w/replacement"
   mv "$w/replacement" "$w/report.json";;
  invalid-step-number)
   sed '/"name":"Set up job"/s/"number":7/"number":0/' "$w/report.json" > "$w/replacement"
   mv "$w/replacement" "$w/report.json";;
  conflicting-step-number)
   sed '/"name":"Set up job"/s/"number":7/"number":8/' "$w/report.json" > "$w/replacement"
   mv "$w/replacement" "$w/report.json";;
 esac
 rc=0;run "$w/candidate" < "$w/report.json" > "$w/out" || rc=$?
 [ "$rc" = 2 ] || { echo "FAIL: unexpectedly accepted $change";exit 1; }
 sh "$policy/format.sh" validate "$w/out"
 awk -F '\t' '$1=="result" && $2=="pr-build-required" && $3=="blocked" {n++} END{exit n!=1}' "$w/out"
done
printf '%s\n' 'PASS: policy-pr-build-report'
