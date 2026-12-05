#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/required-skip-policy.md -- a proved skip can satisfy the aggregate gate while collect and publish still need fresh successful work.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-required-skip.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
for path in .github/actions/required-gate/action.yml scripts/required-gate.sh scripts/policy/required-gate-library.awk scripts/policy/required-gate-runtime.awk scripts/policy/structured/read.sh scripts/policy/structured/json-library.awk scripts/policy/structured/json.awk scripts/policy/structured/validate.awk scripts/policy/format.sh;do
 mkdir -p "$r/$(dirname "$path")";cp "$here/$path" "$r/$path"
done
mkdir -p "$r/.github/workflows"
workflow=$r/.github/workflows/release.yml
cat > "$w/healthy-workflow" <<'YAML'
on: [pull_request, workflow_dispatch]
jobs:
  build:
    if: ${{ !inputs.reuse && !inputs.force_skip_build }}
    runs-on: ubuntu-latest
    steps: [{run: build}]
  smoke:
    needs: build
    if: ${{ inputs.publish && !inputs.force_skip_smoke }}
    runs-on: macos-latest
    steps: [{run: smoke}]
  collect:
    needs: build
    if: inputs.publish
    runs-on: ubuntu-latest
    steps: [{run: collect}]
  publish:
    needs: [collect, smoke]
    if: inputs.publish
    runs-on: ubuntu-latest
    steps: [{run: publish}]
  required:
    needs: [build, smoke, collect, publish]
    if: ${{ !cancelled() }}
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with: {persist-credentials: false}
      - uses: ./.github/actions/required-gate
        with:
          needs: ${{ toJSON(needs) }}
YAML
cp "$w/healthy-workflow" "$workflow"
printf 'These fixture steps stand for the build, smoke, collect and publishing operations.\n' > "$r/review.txt"
printf '{".github/workflows/release.yml":"release.contracts.tsv"}\n' > "$r/graph-contracts.json"
write_contract() {
 sha=$(shasum -a 256 < "$workflow" | cut -c1-64)
 {
  printf 'schema\tshipyard-workflow-contracts/v1\nidentity\tsource-path\t.github/workflows/release.yml\nidentity\tsource-sha256\t%s\n' "$sha"
  printf 'operation\tbuild\t0\tbuild\treviewed-product\noperation\tsmoke\t0\tmodern-smoke\treviewed-product\n'
  printf 'operation\tcollect\t0\tcollect\treviewed-product\noperation\tpublish\t0\tpublish\treviewed-product\n'
  printf 'operation\trequired\t0\tauxiliary\treviewed-product\noperation\trequired\t1\tauxiliary\treviewed-product\nend\t8\n'
 } > "$r/release.contracts.tsv"
 sha=$(shasum -a 256 < "$r/release.contracts.tsv" | cut -c1-64)
 printf 'release.contracts.tsv\t%s\tproduct-specific\tclassifies fixture roles\treview.txt\twhen workflow changes\t-\t-\n' "$sha" > "$r/compatibility-decisions.tsv"
 git -C "$r" add -A
}
cat > "$w/healthy" <<'JSON'
{"cases":[
 {"name":"feedback","context":{"github":{"event_name":"pull_request","ref":"refs/pull/2/merge"},"inputs":{"publish":false,"reuse":false,"force_skip_build":false,"force_skip_smoke":false}},"policy":{"publish":false,"reuse":false},"cancelled":false,"outcomes":{"root/build":"success","root/smoke":"success","root/collect":"success","root/publish":"success","root/required":"success"},"step_outcomes":{"root/build":["success"],"root/smoke":["success"],"root/collect":["success"],"root/publish":["success"],"root/required":["success","success"]},"step_outputs":{}},
 {"name":"reused","context":{"github":{"event_name":"workflow_dispatch","ref":"refs/heads/main"},"inputs":{"publish":false,"reuse":true,"force_skip_build":false,"force_skip_smoke":false}},"policy":{"publish":false,"reuse":true},"cancelled":false,"outcomes":{"root/build":"success","root/smoke":"success","root/collect":"success","root/publish":"success","root/required":"success"},"step_outcomes":{"root/build":["success"],"root/smoke":["success"],"root/collect":["success"],"root/publish":["success"],"root/required":["success","success"]},"step_outputs":{}},
 {"name":"fresh-release","context":{"github":{"event_name":"workflow_dispatch","ref":"refs/heads/main"},"inputs":{"publish":true,"reuse":false,"force_skip_build":false,"force_skip_smoke":false}},"policy":{"publish":true,"reuse":false},"cancelled":false,"outcomes":{"root/build":"success","root/smoke":"success","root/collect":"success","root/publish":"success","root/required":"success"},"step_outcomes":{"root/build":["success"],"root/smoke":["success"],"root/collect":["success"],"root/publish":["success"],"root/required":["success","success"]},"step_outputs":{}},
 {"name":"shipping-work-skipped","context":{"github":{"event_name":"workflow_dispatch","ref":"refs/heads/main"},"inputs":{"publish":true,"reuse":false,"force_skip_build":true,"force_skip_smoke":false}},"policy":{"publish":true,"reuse":false},"cancelled":false,"outcomes":{"root/build":"success","root/smoke":"success","root/collect":"success","root/publish":"success","root/required":"success"},"step_outcomes":{"root/build":["success"],"root/smoke":["success"],"root/collect":["success"],"root/publish":["success"],"root/required":["success","success"]},"step_outputs":{}},
 {"name":"shipping-smoke-skipped","context":{"github":{"event_name":"workflow_dispatch","ref":"refs/heads/main"},"inputs":{"publish":true,"reuse":false,"force_skip_build":false,"force_skip_smoke":true}},"policy":{"publish":true,"reuse":false},"cancelled":false,"outcomes":{"root/build":"success","root/smoke":"success","root/collect":"success","root/publish":"success","root/required":"success"},"step_outcomes":{"root/build":["success"],"root/smoke":["success"],"root/collect":["success"],"root/publish":["success"],"root/required":["success","success"]},"step_outputs":{}}
]}
JSON
cp "$w/healthy" "$w/contexts"
run() {
 want=$1;name=$2
 write_contract
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/release.yml --out "$w/$name.closure"
 rc=0
 sh "$here/scripts/policy/workflow/model.sh" graph --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/release.yml --closure "$w/$name.closure" --contexts "$w/contexts" --scope required-skip-policy --contracts graph-contracts.json --out "$w/$name.report" > "$w/out" 2> "$w/err" || rc=$?
 if [ "$rc" != "$want" ];then cat "$w/err";echo "FAIL: $name got $rc expected $want";exit 1;fi
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else grep -q '^end' "$w/$name.report";fi
}
verdict() {
 awk -F '\t' -v case_name="$2" -v operation="$3" -v want="$4" '$1=="verdict" && $2=="required-skip-policy" && $3==case_name && $4==operation && $5==want {n++} END{exit n!=1}' "$w/$1.report"
}
run 0 healthy
verdict healthy reused root/required pass
verdict healthy fresh-release root/publish/0 pass
awk '{if(/^  collect:$/)collect=1;else if(/^  publish:$/)collect=0;if(collect && /if: inputs.publish/)print "    if: always() && inputs.publish";else print}' "$w/healthy-workflow" > "$workflow"
run 1 unsafe-collect
verdict unsafe-collect shipping-work-skipped root/collect/0 fail
awk '{if(/^  publish:$/)publish=1;else if(/^  required:$/)publish=0;if(publish && /if: inputs.publish/)print "    if: always() && inputs.publish";else print}' "$w/healthy-workflow" > "$workflow"
run 1 unsafe-publish
verdict unsafe-publish shipping-work-skipped root/publish/0 fail
verdict unsafe-publish shipping-smoke-skipped root/publish/0 fail
sed 's/if: ${{ !cancelled() }}/if: success()/' "$w/healthy-workflow" > "$workflow"
run 1 missing-required-on-skip
verdict missing-required-on-skip reused root/required fail
sed 's/persist-credentials: false/persist-credentials: false, ref: another-branch/' "$w/healthy-workflow" > "$workflow"
run 1 wrong-candidate-root
cp "$w/healthy-workflow" "$workflow"
sed '/"name":"shipping-smoke-skipped"/d; /"name":"shipping-work-skipped"/s/,$//' "$w/healthy" > "$w/contexts"
run 2 omitted-countercase
printf 'PASS: policy-required-skip\n'
