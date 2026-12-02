#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/read.awk -- folded block breaks, chomping and unsupported input retain exact semantics or fail closed.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-scalars.XXXXXX");trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/workflow/model.sh
cat > "$w/blocks" <<'YAML'
leading: >-

  first
  second

  third
    indented
  fourth
strip: |-
  one

keep: |+
  two

blank: |

quoted: 'one ''two'''
plain: echo ' # YAML comment
YAML
sh "$S" read "$w/blocks" --out "$w/model"
awk -F '\t' '$1=="scalar" {v[$2]=$4} END {exit !(v["$/leading"]=="%0Afirst second%0Athird%0A  indented%0Afourth" && v["$/strip"]=="one" && v["$/keep"]=="two%0A%0A" && v["$/blank"]=="" && v["$/quoted"]=="one '\''two'\''" && v["$/plain"]=="echo '\''")}' "$w/model" || { cat "$w/model"; echo 'FAIL: YAML block scalar folding';exit 1; }
for content in 'key: {plain:value}' 'key: [a[b]' 'key:\001bad' 'key: "bad\\q"';do
 printf '%b\n' "$content" > "$w/bad";rc=0
 sh "$S" read "$w/bad" --out "$w/no" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/no" ] || { echo "FAIL: unsupported YAML accepted: $content";exit 1; }
done
printf 'key: \300\257\n' > "$w/bad"
rc=0;sh "$S" read "$w/bad" --out "$w/no" > "$w/out" 2> "$w/err" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/no" ] || { echo 'FAIL: invalid UTF-8 accepted';exit 1; }
printf 'PASS: policy-workflow-scalars\n'
