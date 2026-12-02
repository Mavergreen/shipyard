#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- recursive leaf steps use the shared step engine; eligible PR caller bindings cannot hide signing-key requests.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-graph-steps.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
POLICY_GRAPH_STEPS_MARKER=$w/executed;export POLICY_GRAPH_STEPS_MARKER
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: [push, pull_request]
jobs:
  call:
    if: github.event_name != 'pull_request'
    uses: ./.github/workflows/lib.yml
    secrets:
      SPARKLE_PRIVATE_KEY: ${{ secrets.SPARKLE_PRIVATE_KEY }}
YAML
cat > "$r/.github/workflows/lib.yml" <<'YAML'
on:
  workflow_call:
    secrets:
      SPARKLE_PRIVATE_KEY: {required: false}
jobs:
  work:
    runs-on: ubuntu-latest
    steps:
      - id: sign
        if: github.event_name != 'pull_request'
        run: |
          touch "$POLICY_GRAPH_STEPS_MARKER"
          sign ${{ secrets.SPARKLE_PRIVATE_KEY }}
      - id: scan
        if: always()
        run: scan
YAML
cat > "$w/contexts" <<'JSON'
{"cases":[
 {"name":"failed-sign","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/call":"failure","root/call/work":"failure"},"step_outcomes":{"root/call/work":["failure","success"]},"step_outputs":{}},
 {"name":"pr","context":{"github":{"event_name":"pull_request"}},"cancelled":false,"outcomes":{"root/call":"success","root/call/work":"success"},"step_outcomes":{"root/call/work":["success","success"]},"step_outputs":{}}
]}
JSON
git -C "$r" add .
S=$here/scripts/policy/workflow/model.sh
run() {
 want=$1;name=$2;scope=$3
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$S" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name.closure"
 rc=0;sh "$S" graph --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --contexts "$w/contexts" --scope "$scope" --out "$w/$name.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else grep '^end' "$w/$name.report" >/dev/null;fi
}
run 0 recursive-steps steps
awk -F '\t' '$1=="step" {state[$2 "/" $3 "/" $4]=$5 "/" $6} END{exit !(state["failed-sign/root/call/work/0"]=="failure/failure" && state["failed-sign/root/call/work/1"]=="success/success" && state["pr/root/call/work/0"]=="skipped/skipped")}' "$w/recursive-steps.report"
cp "$r/.github/workflows/lib.yml" "$w/library"
cp "$w/contexts" "$w/original-contexts"
sed -e 's/"failure"/"success"/g' "$w/original-contexts" > "$w/contexts"
sed "s/if: always()/if: steps.sign.outputs.ready == ''/" "$w/library" > "$r/.github/workflows/lib.yml"
run 2 missing-producer-output-facts steps
sed 's/"step_outputs":{}/"step_outputs":{"root\/call\/work":{"sign":{"ready":"yes"}}}/g' "$w/contexts" > "$w/known";cp "$w/known" "$w/contexts"
run 0 explicit-producer-output-facts steps
awk -F '\t' '$1=="step" && $2=="failed-sign" && $3=="root/call/work" && $4==1 && $5=="skipped" {ok=1} END{exit !ok}' "$w/explicit-producer-output-facts.report"
cp "$w/contexts" "$w/output-contexts"
awk '/    runs-on:/ {print "    outputs:";print "      ready: ${{ steps.sign.outputs.ready }}"} {print}' "$r/.github/workflows/lib.yml" > "$w/with-job-output"
cp "$w/with-job-output" "$r/.github/workflows/lib.yml"
run 0 source-step-output-flow steps
awk -F '\t' '$1=="output" && $2=="failed-sign" && $3=="root/call" && $4=="work" && $5=="ready" {ok=1} END{exit !ok}' "$w/source-step-output-flow.report"
awk -F '\t' '$1=="assumption" && $2=="failed-sign" && $3=="root/call/work" && $4=="sign" && $5=="ready" && $6=="supplied-step-output" {ok=1} END{exit !ok}' "$w/source-step-output-flow.report"
sed "s/if: always()/if: steps.sign.outputs.ready == ''/" "$w/library" > "$r/.github/workflows/lib.yml"
cp "$w/contexts" "$w/known-contexts"
sed 's/"sign":/"absent":/g' "$w/known-contexts" > "$w/contexts"
run 2 output-for-unknown-step steps
sed 's/"ready":"yes"/"ready":true/g' "$w/known-contexts" > "$w/contexts"
run 2 nonstring-step-output steps
cp "$w/library" "$r/.github/workflows/lib.yml"
cp "$w/original-contexts" "$w/contexts"
run 0 guarded-caller signing-key-isolation
cp "$r/.github/workflows/ci.yml" "$w/caller"
sed "s/if: github.event_name != 'pull_request'/if: true/" "$w/caller" > "$r/.github/workflows/ci.yml"
run 1 exposed-caller signing-key-isolation
awk -F '\t' '$1=="verdict" && $2=="signing-key-pr-isolation" && $3=="pr" && $5=="fail" {ok=1} END{exit !ok}' "$w/exposed-caller.report"
awk '/    secrets:/ {print "    secrets: inherit";next} /      SPARKLE_PRIVATE_KEY:/ {next} {print}' "$r/.github/workflows/ci.yml" > "$w/inherit";cp "$w/inherit" "$r/.github/workflows/ci.yml"
run 2 bulk-caller-needs-flow-contract signing-key-isolation
cp "$w/caller" "$r/.github/workflows/ci.yml"
sed 's/"root\/call\/work":\["failure","success"\]/"root\/call\/work":[]/' "$w/contexts" > "$w/short";cp "$w/short" "$w/contexts"
run 2 missing-step-facts steps
cp "$w/original-contexts" "$w/contexts"
{ printf '%s\n' 'env: ${{ secrets }}';cat "$w/library"; } > "$r/.github/workflows/lib.yml"
run 2 opaque-env-container steps
grep 'unsupported expression-field container' "$w/error" >/dev/null
[ ! -e "$w/executed" ] || { echo 'FAIL: graph step simulation executed product code';exit 1; }
printf 'PASS: policy-workflow-graph-steps\n'
