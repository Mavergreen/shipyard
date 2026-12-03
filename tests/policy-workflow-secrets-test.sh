#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- actual eligible fields referencing the signing key fail PR isolation; literal tokens cannot satisfy or trigger the observation.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-secrets.XXXXXX");trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/workflow/model.sh
cat > "$w/workflow" <<'YAML'
on: [push, pull_request]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - if: github.event_name != 'pull_request'
        env:
          SPARKLE_PRIVATE_KEY: ${{ secrets.SPARKLE_PRIVATE_KEY }}
        run: sign
      - run: echo 'the literal words secrets.SPARKLE_PRIVATE_KEY'
YAML
cat > "$w/contexts" <<'JSON'
{"cases":[{"name":"pr","context":{"github":{"event_name":"pull_request"}},"cancelled":false,"outcomes":{"build":"success"},"outputs":{},"step_outcomes":{"build":["success","success"]},"step_outputs":{}}]}
JSON
sh "$S" read "$w/workflow" --out "$w/good"
sh "$S" evaluate --model "$w/good" --contexts "$w/contexts" --scope signing-key-isolation --out "$w/pass"
# spec: scripts/policy/workflow/evaluate.sh -- Removing the guard changes actual eligibility, not just a string-presence heuristic.
sed "s/- if: github.event_name.*/- name: unconditional/" "$w/workflow" > "$w/unconditional"
sh "$S" read "$w/unconditional" --out "$w/bad"
rc=0;sh "$S" evaluate --model "$w/bad" --contexts "$w/contexts" --scope signing-key-isolation --out "$w/fail" || rc=$?
[ "$rc" = 1 ] && [ -s "$w/fail" ] || { echo 'FAIL: PR signing-key request was not a complete violation';exit 1; }
awk -F '\t' '$1=="verdict" && $2=="signing-key-pr-isolation" && $3=="pr" && $5=="fail" {ok=1} $1=="end" {end=1} END {exit !(ok && end)}' "$w/fail"
printf 'PASS: policy-workflow-secrets\n'
