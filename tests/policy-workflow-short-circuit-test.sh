#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/expressions.awk -- logical operators parse all syntax but evaluate only the selected operand, preserving actual GitHub operand/status behavior.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-short-circuit.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/context" <<'JSON'
{"cases":[{"name":"short-circuit","context":{},"cancelled":false,"outcomes":{"base":"success","selected":"success"},"outputs":{"base":{}}}]}
JSON
run() {
 expression=$1;want=$2;state=$3
 cat > "$w/workflow" <<'WORKFLOW'
on: push
jobs:
  base:
    runs-on: ubuntu-latest
    steps: [{run: ':'}]
  selected:
    needs: base
    runs-on: ubuntu-latest
WORKFLOW
 printf '    if: %s\n    steps: [{run: '\'':'\''}]\n' "$expression" >> "$w/workflow"
 rm -f "$w/model" "$w/result"
 sh "$here/scripts/policy/workflow/model.sh" read "$w/workflow" --out "$w/model"
 rc=0;sh "$here/scripts/policy/workflow/model.sh" evaluate --model "$w/model" --contexts "$w/context" --out "$w/result" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: short circuit exit $rc, want $want: $expression";cat "$w/error";exit 1; }
 if [ "$want" = 0 ];then
  awk -F '\t' -v state="$state" '$1=="job" && $2=="short-circuit" && $3=="selected" && $4==state {n++} END{exit n!=1}' "$w/result" || { echo 'FAIL: wrong selected-operand result';cat "$w/result";exit 1; }
 else [ ! -e "$w/result" ] || { echo 'FAIL: unavailable or invalid expression published output';exit 1; };fi
}
run "true || fromJSON(needs.base.outputs.missing)" 0 success
run "false && fromJSON(needs.base.outputs.missing)" 0 skipped
run "false && fromJSON(needs.base.outputs.missing) || true" 0 success
run "true || (false && fromJSON(needs.base.outputs.missing))" 0 success
run "false || fromJSON(needs.base.outputs.missing)" 2 -
run "true && fromJSON(needs.base.outputs.missing)" 2 -
run "true || noSuchFunction()" 2 -
run "true || (false &&)" 2 -
printf 'PASS: policy-workflow-short-circuit\n'
