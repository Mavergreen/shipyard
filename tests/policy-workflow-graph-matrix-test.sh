#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/graph.sh -- job conditions precede matrix expansion; supplied aggregate outcomes do not prove tuple execution.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/graph-matrix.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: [push, pull_request]
jobs:
  build:
    runs-on: ubuntu-latest
    strategy:
      fail-fast: false
      max-parallel: 2
      matrix:
        arch: [x86_64, arm64]
    steps: [{run: 'echo ${{ matrix.arch }}'}]
  required:
    needs: build
    if: always()
    runs-on: ubuntu-latest
    steps: [{run: 'true'}]
YAML
cat > "$w/contexts" <<'JSON'
{"cases":[
 {"name":"success","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/build":"success","root/required":"success"},"step_outcomes":{"root/build":["success"],"root/required":["success"]},"step_outputs":{}},
 {"name":"failed-build","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/build":"failure","root/required":"failure"},"step_outcomes":{"root/build":["failure"],"root/required":["failure"]},"step_outputs":{}}
]}
JSON
run() {
 want=$1;name=$2;scope=${3:-job-conditions}
 git -C "$r" add .
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name.closure"
 rc=0;sh "$here/scripts/policy/workflow/model.sh" graph --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --contexts "$w/contexts" --scope "$scope" --out "$w/$name.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else grep '^end' "$w/$name.report" >/dev/null;fi
}
run 0 aggregate-conditions
awk -F '\t' '$1=="matrix-declaration" && $3=="root/build" && $4==2 {n++} $1=="matrix-tuple" {tuples++} $1=="job" && $3=="root" && $4=="required" && $6=="eligible" {gates++} END{exit !(n==2 && tuples==4 && gates==2)}' "$w/aggregate-conditions.report"
cp "$r/.github/workflows/ci.yml" "$w/workflow"
run 2 tuple-execution-not-inferred steps
sed 's/arch: \[x86_64, arm64\]/arch: []/' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 2 empty-matrix
awk '/    strategy:/ {print "    if: false"} /      matrix:/ {print "      matrix: ${{ fromJSON(needs.future.outputs.matrix) }}";drop=1;next} drop && /        arch:/ {next} {print}' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 0 condition-precedes-dynamic-expansion
awk -F '\t' '$1=="matrix-skipped" && $3=="root/build" {n++} $1=="matrix-tuple" {tuples++} END{exit !(n==2 && tuples==0)}' "$w/condition-precedes-dynamic-expansion.report"
sed 's/fromJSON(needs.future.outputs.matrix)/unknownMatrix()/' "$r/.github/workflows/ci.yml" > "$w/invalid";cp "$w/invalid" "$r/.github/workflows/ci.yml"
run 2 unsupported-function-even-when-skipped
sed 's/fail-fast: false/fail-fast: bogus/' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 2 malformed-fail-fast
cat > "$r/.github/workflows/lib.yml" <<'YAML'
on: workflow_call
jobs:
  work:
    runs-on: ubuntu-latest
    steps: [{run: 'true'}]
YAML
awk '/    runs-on: ubuntu-latest/ && !replaced {print "    uses: ./.github/workflows/lib.yml";replaced=1;next} /    steps:/ && !removed {removed=1;next} {print}' "$w/workflow" > "$r/.github/workflows/ci.yml"
sed 's/"root\/build":"success"/"root\/build":"success","root\/build\/work":"success"/g;s/"root\/build":"failure"/"root\/build":"failure","root\/build\/work":"failure"/g' "$w/contexts" > "$w/caller-contexts";cp "$w/caller-contexts" "$w/contexts"
run 2 reusable-matrix-requires-tuple-bindings
printf 'PASS: policy-workflow-graph-matrix\n'
