#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/expressions.sh -- inspect expression references without loading or printing any credential value.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-references.XXXXXX");trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/workflow/expressions.sh
printf "%s\n" "format('key={0}', secrets.SPARKLE_PRIVATE_KEY)" > "$w/expression"
sh "$S" --inspect --expression "$w/expression" --out "$w/result"
awk -F '\t' '$1=="reference" && $2=="secrets/sparkle_private_key" {ok=1} $1=="value" {bad=1} END {exit !(ok && !bad)}' "$w/result" || { cat "$w/result";exit 1; }
printf "%s\n" "secrets[inputs.secret_name]" > "$w/expression"
sh "$S" --inspect --expression "$w/expression" --out "$w/dynamic"
awk -F '\t' '$1=="reference" && $2=="secrets/*" {ok=1} END {exit !ok}' "$w/dynamic"
printf "%s\n" "'secrets.SPARKLE_PRIVATE_KEY'" > "$w/expression"
sh "$S" --inspect --expression "$w/expression" --out "$w/literal"
if grep '^reference[[:space:]]' "$w/literal" >/dev/null;then echo 'FAIL: literal text became secret access';exit 1;fi
printf 'PASS: policy-workflow-references\n'
