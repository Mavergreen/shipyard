#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- dependency outcomes and explicit status functions determine actual conditional eligibility across event contexts.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-events.XXXXXX");trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/workflow/model.sh
cat > "$w/input" <<'YAML'
on: [push, pull_request, workflow_dispatch]
jobs:
  build:
    runs-on: ubuntu-latest
    steps: [{run: 'true'}]
  test:
    needs: build
    runs-on: ubuntu-latest
    steps: [{run: 'true'}]
  publish:
    needs: [build, test]
    if: github.event_name != 'pull_request' && github.ref == 'refs/heads/main' && needs.build.outputs.publish == 'yes'
    runs-on: ubuntu-latest
    steps: [{run: 'true'}]
  required:
    needs: [build, test, publish]
    if: always()
    runs-on: ubuntu-latest
    steps: [{run: 'true'}]
YAML
sh "$S" read "$w/input" --out "$w/model"
cat > "$w/contexts" <<'JSON'
{"cases":[
 {"name":"fork-pr","context":{"github":{"event_name":"pull_request","ref":"refs/pull/1/merge","event":{"pull_request":{"head":{"repo":{"fork":true}}}}}},"cancelled":false,"outcomes":{"build":"success","test":"success","publish":"success","required":"success"},"outputs":{"build":{"publish":"yes"}}},
 {"name":"shipping-main","context":{"github":{"event_name":"push","ref":"refs/heads/main"}},"cancelled":false,"outcomes":{"build":"success","test":"success","publish":"success","required":"success"},"outputs":{"build":{"publish":"yes"}}},
 {"name":"nonshipping-main","context":{"github":{"event_name":"push","ref":"refs/heads/main"}},"cancelled":false,"outcomes":{"build":"success","test":"success","publish":"success","required":"success"},"outputs":{"build":{"publish":"no"}}},
 {"name":"failed-proof","context":{"github":{"event_name":"push","ref":"refs/heads/main"}},"cancelled":false,"outcomes":{"build":"success","test":"failure","publish":"success","required":"success"},"outputs":{"build":{"publish":"yes"}}},
 {"name":"cancelled","context":{"github":{"event_name":"push","ref":"refs/heads/main"}},"cancelled":true,"outcomes":{"build":"cancelled","test":"success","publish":"success","required":"success"},"outputs":{"build":{"publish":"yes"}}}
]}
JSON
sh "$S" evaluate --model "$w/model" --contexts "$w/contexts" --out "$w/results"
awk -F '\t' '$1=="job" {r[$2 "/" $3]=$4} END {exit !(r["fork-pr/publish"]=="skipped" && r["shipping-main/publish"]=="success" && r["nonshipping-main/publish"]=="skipped" && r["failed-proof/publish"]=="skipped" && r["failed-proof/required"]=="success" && r["cancelled/publish"]=="skipped" && r["cancelled/required"]=="success")}' "$w/results" || { cat "$w/results";exit 1; }
for needs in missing publish;do
 sed "s/needs: build/needs: $needs/" "$w/input" > "$w/bad"
 sh "$S" read "$w/bad" --out "$w/bad-model"
 rc=0;sh "$S" evaluate --model "$w/bad-model" --contexts "$w/contexts" --out "$w/no" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/no" ] || { echo "FAIL: unknown need or dependency cycle accepted: $needs";exit 1; }
 rm "$w/bad-model"
done
printf 'PASS: policy-workflow-events\n'
