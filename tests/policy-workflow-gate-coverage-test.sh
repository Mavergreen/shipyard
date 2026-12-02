#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- required gates cover every sibling job and cannot skip or tolerate their aggregate check.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/gate-coverage.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
for path in .github/actions/required-gate/action.yml scripts/required-gate.sh scripts/policy/required-gate-library.awk scripts/policy/required-gate-runtime.awk scripts/policy/structured/read.sh scripts/policy/structured/json-library.awk scripts/policy/structured/json.awk scripts/policy/structured/validate.awk scripts/policy/format.sh;do mkdir -p "$r/$(dirname "$path")";cp "$here/$path" "$r/$path";done
mkdir -p "$r/.github/workflows"
cat > "$w/workflow" <<'YAML'
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps: [{run: build}]
  test:
    runs-on: ubuntu-latest
    steps: [{run: test}]
  required:
    needs: [build, test]
    if: always()
    runs-on: ubuntu-latest
    steps:
      - uses: ./.github/actions/required-gate
        with:
          needs: ${{ toJSON(needs) }}
YAML
cat > "$w/contexts" <<'JSON'
{"cases":[
 {"name":"success","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/build":"success","root/test":"success","root/required":"success"},"step_outcomes":{"root/build":["success"],"root/test":["success"],"root/required":["success"]},"step_outputs":{}},
 {"name":"failed-build","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/build":"failure","root/test":"success","root/required":"failure"},"step_outcomes":{"root/build":["failure"],"root/test":["success"],"root/required":["failure"]},"step_outputs":{}}
]}
JSON
run() {
 want=$1;name=$2
 git -C "$r" add .
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name.closure"
 rc=0;sh "$here/scripts/policy/workflow/model.sh" graph --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --contexts "$w/contexts" --scope required-gates --out "$w/$name.report" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/err";exit 1; }
 grep '^end' "$w/$name.report" >/dev/null
 if [ "$want" = 1 ];then awk -F '\t' '$1=="verdict" && $5=="fail" {found=1} END{exit !found}' "$w/$name.report";fi
}
cp "$w/workflow" "$r/.github/workflows/ci.yml"
run 0 complete
cp "$w/contexts" "$w/original-contexts"
sed 's#"root/required":\["success"\]#"root/required":["skipped"]#' "$w/original-contexts" > "$w/contexts"
run 1 selected-aggregate-reports-skipped
cp "$w/original-contexts" "$w/contexts"
sed 's/needs: \[build, test\]/needs: build/' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 1 missing-sibling
sed '/    if: always()/d' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 1 gate-skips-failed-dependency
awk '{print} /uses: .*required-gate/ {print "        if: false"}' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 1 aggregate-step-skipped
awk '{print} /uses: .*required-gate/ {print "        continue-on-error: true"}' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 1 aggregate-failure-tolerated
sed 's/if: always()/if: ${{ always() \&\& true }}/' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 0 equivalent-condition
awk '{print} /^  test:$/ {print "    if: false"}' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 0 intentional-skip-satisfies-native-predicate
cp "$w/workflow" "$r/.github/workflows/ci.yml"
sed 's#"root/build":"failure"#"root/build":"cancelled"#;s#"root/build":\["failure"\]#"root/build":["cancelled"]#' "$w/original-contexts" > "$w/contexts"
run 0 cancelled-dependency-fails-gate
cp "$w/original-contexts" "$w/contexts"
sed 's#uses: ./.github/actions/required-gate#run: echo arbitrary#' "$w/workflow" | sed '/        with:/,$d' > "$r/.github/workflows/ci.yml"
run 1 unregistered-gate
printf 'PASS: policy-workflow-gate-coverage\n'
