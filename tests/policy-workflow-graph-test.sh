#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- instantiate local reusable jobs, bind typed inputs and derive source-declared outputs in explicit condition simulations.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-graph.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
POLICY_GRAPH_MARKER=$w/executed;export POLICY_GRAPH_MARKER
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: [push, pull_request]
jobs:
  seed:
    runs-on: ubuntu-latest
    outputs:
      enabled: 'true'
    steps: [{run: 'touch "$POLICY_GRAPH_MARKER"'}]
  call:
    needs: seed
    uses: ./.github/workflows/lib.yml
    with:
      enabled: ${{ fromJSON(needs.seed.outputs.enabled) }}
  publish:
    needs: call
    if: github.event_name == 'push' && needs.call.outputs.ready == 'yes'
    runs-on: ubuntu-latest
    steps: [{run: publish}]
YAML
cat > "$r/.github/workflows/lib.yml" <<'YAML'
on:
  workflow_call:
    inputs:
      enabled: {type: boolean, required: true}
    outputs:
      ready:
        value: ${{ jobs.work.outputs.ready }}
jobs:
  work:
    if: inputs.enabled
    runs-on: ubuntu-latest
    outputs:
      ready: 'yes'
    steps: [{run: work}]
YAML
cat > "$w/contexts" <<'JSON'
{"cases":[
 {"name":"main","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/seed":"success","root/call":"success","root/call/work":"success","root/publish":"success"}},
 {"name":"pr","context":{"github":{"event_name":"pull_request"}},"cancelled":false,"outcomes":{"root/seed":"success","root/call":"success","root/call/work":"success","root/publish":"success"}},
 {"name":"failed-seed","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/seed":"failure","root/call":"success","root/call/work":"success","root/publish":"success"}}
]}
JSON
git -C "$r" add .
S=$here/scripts/policy/workflow/model.sh
run() {
 want=$1;name=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$S" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name.closure"
 rc=0;sh "$S" graph --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --contexts "$w/contexts" --out "$w/$name.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else grep '^end' "$w/$name.report" >/dev/null;fi
}
run 0 local-graph
awk -F '\t' '$1=="job" {state[$2 "/" $3 "/" $4]=$5} END{exit !(state["main/root/publish"]=="success" && state["main/root/call/work"]=="success" && state["pr/root/publish"]=="skipped" && state["failed-seed/root/call"]=="skipped" && state["failed-seed/root/call/work"]=="skipped" && state["failed-seed/root/publish"]=="skipped")}' "$w/local-graph.report"
cp "$r/.github/workflows/lib.yml" "$w/library"
sed "s/ready: 'yes'/ready: \"\${{ steps.opaque.outputs.ready }}\"/" "$w/library" > "$r/.github/workflows/lib.yml"
run 2 opaque-output-producer
grep 'registered producer adapter: steps' "$w/error" >/dev/null
cp "$w/library" "$r/.github/workflows/lib.yml"
cp "$w/contexts" "$w/original-contexts"
sed 's/"root\/call\/work":"success"/"root\/call\/work":"failure"/g' "$w/original-contexts" > "$w/contexts"
run 2 inconsistent-caller-result
grep 'caller result contradicts simulated callee jobs' "$w/error" >/dev/null
cp "$w/original-contexts" "$w/contexts"
cp "$r/.github/workflows/ci.yml" "$w/caller"
cat >> "$r/.github/workflows/ci.yml" <<'YAML'
  second:
    uses: ./.github/workflows/lib.yml
    with:
      enabled: false
YAML
sed 's/"root\/publish":"success"/"root\/publish":"success","root\/second":"success","root\/second\/work":"success"/g' "$w/original-contexts" > "$w/contexts"
run 0 separate-call-instances
awk -F '\t' '$1=="job" && $2=="main" && $3=="root/call" && $4=="work" && $5=="success" {a=1} $1=="job" && $2=="main" && $3=="root/second" && $4=="work" && $5=="skipped" {b=1} $1=="assumption" && $2=="main" && $4=="second" {assumption=1} END{exit !(a && b && assumption)}' "$w/separate-call-instances.report"
cp "$w/contexts" "$w/two-call-contexts"
awk '/        value:/ {print "        value: '\''yes'\''";next} {print}' "$w/library" > "$r/.github/workflows/lib.yml"
cat >> "$r/.github/workflows/ci.yml" <<'YAML'
  after-second:
    needs: second
    if: always() && needs.second.outputs.ready == ''
    runs-on: ubuntu-latest
    steps: [{run: observe}]
YAML
sed -e 's/"root\/second":"success"/"root\/second":"skipped"/g' -e 's/"root\/second\/work":"success"/"root\/second\/work":"success","root\/after-second":"success"/g' "$w/two-call-contexts" > "$w/contexts"
run 0 skipped-caller-outputs
awk -F '\t' '$1=="job" && $2=="main" && $3=="root" && $4=="after-second" && $5=="success" {ok=1} END{exit !ok}' "$w/skipped-caller-outputs.report" || { echo 'FAIL: skipped caller retained outputs';cat "$w/skipped-caller-outputs.report";exit 1; }
cp "$w/library" "$r/.github/workflows/lib.yml"
cp "$w/caller" "$r/.github/workflows/ci.yml"
sed 's/,"root\/call\/work":"success"//g' "$w/original-contexts" > "$w/contexts"
run 2 missing-instance-result
cp "$w/original-contexts" "$w/contexts"
awk '/    needs: call$/ {print "    needs: seed";next} /    if: github.event_name/ {print "    if: always() && needs.seed.outputs.enabled == '\''true'\''";next} {print}' "$w/caller" > "$r/.github/workflows/ci.yml"
run 2 unavailable-failed-output
 grep 'failed/cancelled output requires an explicit producer/status contract' "$w/error" >/dev/null
cp "$w/caller" "$r/.github/workflows/ci.yml"
sed 's/needs: seed/needs: nonexistent/' "$r/.github/workflows/ci.yml" > "$w/change";cp "$w/change" "$r/.github/workflows/ci.yml"
run 2 unknown-needs
[ ! -e "$w/executed" ] || { echo 'FAIL: condition simulation executed product code';exit 1; }
printf 'PASS: policy-workflow-graph\n'
