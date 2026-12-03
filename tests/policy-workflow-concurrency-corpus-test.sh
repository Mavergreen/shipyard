#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/workflow.sh -- every frozen canonical release workflow passes the complete source-bound queue property through the registered adapter.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/queue-corpus.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows"
awk -F '\t' 'NR>1 && $3~/^\.github\/workflows\/release[.]ya?ml$/ {print $4 "\t" $5}' "$here/tests/fixtures/policy/workflows/index.tsv" > "$w/fixtures"
[ -s "$w/fixtures" ] || { echo 'FAIL: no frozen release queue subjects';exit 1; }
count=0;tab=$(printf '\t')
while IFS="$tab" read -r expected fixture;do
 cp "$here/tests/fixtures/policy/workflows/$fixture" "$r/.github/workflows/release.yml"
 shasum -a 256 < "$r/.github/workflows/release.yml" > "$w/hash";read -r actual rest < "$w/hash"
 [ "$actual" = "$expected" ] || { echo "FAIL: changed release corpus $fixture";exit 1; }
 git -C "$r" add .github/workflows/release.yml
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
 sh "$here/scripts/policy/rules/workflow.sh" release-concurrency --root "$r" --snapshot "$w/snapshot" --kind product > "$w/report"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' '$1=="result" {n++;if($2!="release-concurrency" || $3!="pass")bad=1} END{exit bad || n<3}' "$w/report" || { echo "FAIL: queue property corpus $fixture";cat "$w/report";exit 1; }
 rm "$w/snapshot"
 count=$((count+1))
done < "$w/fixtures"
printf 'PASS: policy-workflow-concurrency-corpus (%s release workflows)\n' "$count"
