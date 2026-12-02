#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/structured/read.sh -- portable structured CTest discovery rejects partial, duplicate or malformed JSON.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-json.XXXXXX")"; trap 'rm -rf "$w"' EXIT
S="$here/scripts/policy/structured/read.sh"
printf '%s\n' '{"on":"yes","tests":[{"name":"a test","command":["a b","100%","line\nend"]}],"nested":{"a/b~c":true},"unicode":"\u03bb\ud83c\udf31"}' > "$w/input"
sh "$S" read-json "$w/input" --out "$w/model"
awk -F '\t' '$1=="scalar" && $2=="$/tests/0/name" && $3=="string" && $4=="a test" {name=1} $1=="scalar" && $2=="$/nested/a~1b~0c" && $3=="boolean" && $4=="true" {pointer=1} $1=="scalar" && $2=="$/unicode" && $4=="λ🌱" {unicode=1} $1=="scalar" && $2=="$/tests/0/command/2" && $4=="line%0Aend" {newline=1} END {exit !(name && pointer && unicode && newline)}' "$w/model"
for content in '{"duplicate":1,"duplicate":2}' '{"a":1} trailing' '{"tests":[' '{"number":01}' '{"escape":"\q"}' '{"nul":"\u0000"}' '{"unicode":"\ud800"}'; do
 printf '%s\n' "$content" > "$w/bad"
 rc=0; sh "$S" read-json "$w/bad" --out "$w/no-model" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/no-model" ] || { echo "FAIL: malformed JSON accepted: $content"; exit 1; }
done
printf 'PASS: policy-json-reader\n'
