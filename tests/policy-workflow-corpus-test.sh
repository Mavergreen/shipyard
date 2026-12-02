#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- every frozen workflow retains its recorded typed model on every host, with no live fetch.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
corpus=$here/tests/fixtures/policy/workflows
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-corpus.XXXXXX");trap 'rm -rf "$w"' EXIT
printf 'README.txt\nindex.tsv\n' > "$w/expected"
count=0
while IFS="$(printf '\t')" read -r repo rev path sha fixture model_sha;do
 [ "$repo" != repo ] || continue
 case "$fixture" in */*|''|.*)exit 1;;*.workflow);;*)exit 1;;esac
 printf '%s\n' "$fixture" >> "$w/expected"
 [ "${#rev}" = 40 ] && [ "${#sha}" = 64 ] && [ "${#model_sha}" = 64 ] || exit 1
 shasum -a 256 < "$corpus/$fixture" > "$w/hash";read -r actual rest < "$w/hash"
 [ "$actual" = "$sha" ] || { echo "FAIL: changed corpus $fixture";exit 1; }
 sh "$here/scripts/policy/workflow/model.sh" read "$corpus/$fixture" --revision "$rev" --out "$w/model"
 awk -F '\t' '$1~/^(map|list|scalar)$/' "$w/model" > "$w/nodes"
 shasum -a 256 < "$w/nodes" > "$w/hash";read -r actual rest < "$w/hash"
 [ "$actual" = "$model_sha" ] || { echo "FAIL: changed semantic model $fixture";exit 1; }
 rm "$w/model";count=$((count+1))
done < "$corpus/index.tsv"
(cd "$corpus" && find . ! -type d -print) > "$w/found" || exit 1
awk '{sub(/^[.]\//, "");print}' "$w/found" | LC_ALL=C sort > "$w/actual"
LC_ALL=C sort "$w/expected" > "$w/expected-sorted"
[ "$count" -gt 0 ] && cmp -s "$w/expected-sorted" "$w/actual" || { echo 'FAIL: incomplete workflow corpus';exit 1; }
printf 'PASS: policy-workflow-corpus (%s frozen workflows)\n' "$count"
