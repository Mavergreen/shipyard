#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- a source-verified native gate cannot report successful hypothetical results that contradict its actual dependency predicate.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/gate-producer.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
for path in .github/actions/required-gate/action.yml scripts/required-gate.sh scripts/policy/required-gate-library.awk scripts/policy/required-gate-runtime.awk scripts/policy/structured/read.sh scripts/policy/structured/json-library.awk scripts/policy/structured/json.awk scripts/policy/structured/validate.awk scripts/policy/format.sh;do mkdir -p "$r/$(dirname "$path")";cp "$here/$path" "$r/$path";done
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps: [{run: build}]
  gate:
    needs: build
    if: always()
    runs-on: ubuntu-latest
    steps:
      - uses: ./.github/actions/required-gate
        with:
          needs: ${{ toJSON(needs) }}
YAML
cat > "$w/contexts" <<'JSON'
{"cases":[
 {"name":"success","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/build":"success","root/gate":"success"},"step_outcomes":{"root/build":["success"],"root/gate":["success"]},"step_outputs":{}},
 {"name":"failed-build","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/build":"failure","root/gate":"failure"},"step_outcomes":{"root/build":["failure"],"root/gate":["failure"]},"step_outputs":{}}
]}
JSON
run() {
 want=$1;name=$2
 git -C "$r" add .
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name.closure"
 rc=0;sh "$here/scripts/policy/workflow/model.sh" graph --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --contexts "$w/contexts" --scope steps --out "$w/$name.report" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/err";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else grep '^end' "$w/$name.report" >/dev/null;fi
}
run 0 actual-predicate-compatible
cp "$w/contexts" "$w/original-contexts";cp "$r/.github/workflows/ci.yml" "$w/workflow"
sed -e 's/"root\/gate":"failure"/"root\/gate":"success"/g' -e 's/"root\/gate":\["failure"\]/"root\/gate":["success"]/g' "$w/original-contexts" > "$w/contexts"
run 2 impossible-successful-gate
cp "$w/original-contexts" "$w/contexts"
awk '/          needs:/ {print "          needs: '\''{\"build\":{\"result\":\"success\"}}'\''";next} {print}' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 2 fabricated-needs-input
count=0
while IFS= read -r expression;do
 count=$((count+1))
 awk -v expression="$expression" '/          needs:/ {print "          needs: " expression;next} {print}' "$w/workflow" > "$r/.github/workflows/ci.yml"
 run 2 "transformed-needs-$count"
done <<'EXPRESSIONS'
${{ true || toJSON(needs) }}
${{ true && toJSON(needs) }}
${{ toJSON(needs) || '{}' }}
${{ format('{0}', toJSON(needs)) }}
${{ toJSON(needs.build) }}
EXPRESSIONS
awk '/          needs:/ {print "          needs: ${{ toJson( ( needs ) ) }}";next} {print}' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 0 equivalent-pure-expression
sed -e 's/"root\/gate":"success"/"root\/gate":"failure"/g' -e 's/"root\/gate":\["success"\]/"root\/gate":["failure"]/g' "$w/original-contexts" > "$w/contexts"
run 0 infrastructure-failure-remains-possible
cp "$w/original-contexts" "$w/contexts"
cp "$w/workflow" "$r/.github/workflows/ci.yml"
printf '\n' >> "$r/scripts/required-gate.sh"
run 2 changed-registered-producer
printf 'PASS: policy-workflow-gate-producer\n'
