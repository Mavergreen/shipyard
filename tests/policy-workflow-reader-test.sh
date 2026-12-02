#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- duplicate YAML, scalar loss and malformed workflows cannot become valid partial models.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-reader.XXXXXX"); trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/workflow/model.sh
cat > "$w/good.yml" <<'YAML'
name: 'quoted # name'
on: [push, pull_request]
permissions: {contents: read, actions: write}
jobs:
  build:
    needs: [first, "second"]
    if: >-
      github.event_name == 'push' &&
      github.ref == 'refs/heads/main'
    steps:
      - name: "a: b # c"
        run: |
          printf '%s\n' 'literal # retained'

          echo done
      - run: echo second
YAML
sh "$S" read "$w/good.yml" --out "$w/model"
awk -F '\t' '
 $1=="list" && $2=="$/on" {on=1}
 $1=="scalar" && $2=="$/name" && $4=="quoted # name" {quoted=1}
 $1=="scalar" && $2=="$/permissions/contents" && $4=="read" {inline=1}
 $1=="scalar" && $2=="$/jobs/build/if" && $4=="github.event_name == '\''push'\'' && github.ref == '\''refs/heads/main'\''" {folded=1}
 $1=="scalar" && $2=="$/jobs/build/steps/0/run" && $4=="printf '\''%25s\\n'\'' '\''literal # retained'\''%0A%0Aecho done%0A" {literal=1}
 $1=="scalar" && $2=="$/jobs/build/steps/1/run" && $4=="echo second" {second=1}
 END {exit !(on && quoted && inline && folded && literal && second)}' "$w/model" || { cat "$w/model"; echo 'FAIL: structured YAML semantics'; exit 1; }
for content in 'jobs:\n  build:\n    with:\n      ref: main\n    with:\n      ref: next' 'on: [push' 'jobs:\n   build: yes\n  other: no' 'key: "unterminated' 'key: &anchor value' 'key: *anchor' 'key: !custom value' 'key: {a: one, a: two}' 'key: value\nkey: other'; do
 printf '%b\n' "$content" > "$w/bad.yml"
 rc=0; sh "$S" read "$w/bad.yml" --out "$w/no-model" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/no-model" ] && grep -E 'bad.yml:[0-9]+:' "$w/error" >/dev/null || { echo "FAIL: malformed YAML accepted: $content"; cat "$w/error"; exit 1; }
done
printf 'PASS: policy-workflow-reader\n'
