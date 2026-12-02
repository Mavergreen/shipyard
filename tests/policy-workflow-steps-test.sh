#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- signing failures change later default eligibility; always() scanning and continue-on-error conclusions remain distinct.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-steps.XXXXXX");trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/workflow/model.sh
cat > "$w/workflow" <<'YAML'
on: [push, pull_request]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - id: sign
        if: github.event_name != 'pull_request'
        run: sign
      - id: scan
        if: always()
        run: scan
      - id: ordinary
        run: ordinary
      - id: diagnostic
        if: failure()
        continue-on-error: true
        run: diagnostic
YAML
sh "$S" read "$w/workflow" --out "$w/model"
cat > "$w/contexts" <<'JSON'
{"cases":[
 {"name":"failed-sign","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"build":"failure"},"outputs":{},"step_outcomes":{"build":["failure","success","success","failure"]},"step_outputs":{}},
 {"name":"pr","context":{"github":{"event_name":"pull_request"}},"cancelled":false,"outcomes":{"build":"success"},"outputs":{},"step_outcomes":{"build":["success","success","success","success"]},"step_outputs":{}}
]}
JSON
sh "$S" evaluate --model "$w/model" --contexts "$w/contexts" --scope steps --out "$w/results"
awk -F '\t' '$1=="step" {r[$2 "/" $3 "/" $4]=$5 "/" $6} END {exit !(r["failed-sign/build/0"]=="failure/failure" && r["failed-sign/build/1"]=="success/success" && r["failed-sign/build/2"]=="skipped/skipped" && r["failed-sign/build/3"]=="failure/success" && r["pr/build/0"]=="skipped/skipped" && r["pr/build/2"]=="success/success")}' "$w/results" || { cat "$w/results";exit 1; }
sed 's/"failure","success","success","failure"/"failure"/' "$w/contexts" > "$w/short"
rc=0;sh "$S" evaluate --model "$w/model" --contexts "$w/short" --scope steps --out "$w/no" > "$w/out" 2> "$w/err" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/no" ] || { echo 'FAIL: missing step outcomes silently passed';exit 1; }
printf 'PASS: policy-workflow-steps\n'
