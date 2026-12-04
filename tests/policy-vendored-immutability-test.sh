#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/ownership.sh -- checkout reports fresh source-bound ownership of pinned upstream trees.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-vendored-immutability.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo;scripts=$here/scripts
policy_fixture "$r"

# Standalone runner development can precede the shared registry change.
if ! awk -F '\t' '$1=="vendored-tree-immutable" && $8=="implemented" {found=1} END{exit !found}' "$scripts/policy/registry.tsv";then
 if [ -f "$scripts/policy/rules/ownership.sh" ];then
  cp -pR "$scripts" "$w/scripts"
  scripts=$w/scripts
  awk -F '\t' 'BEGIN{OFS="\t"} $1=="vendored-tree-immutable" {$4="rules/ownership.sh";$8="implemented"} {print}' "$scripts/policy/registry.tsv" > "$w/registry"
  cp "$w/registry" "$scripts/policy/registry.tsv"
 fi
fi
assert_result() {
 awk -F '\t' -v verdict="$1" '$1=="result" && $2=="vendored-tree-immutable" {n++;if($3==verdict)found=1} END{exit !(n==1 && found)}' "$2" ||
  { echo "FAIL: missing vendored-tree-immutable $1";cat "$2";exit 1; }
}
run() {
 expected=$1;verdict=$2;shift 2
 rc=0;sh "$scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $verdict exited $rc, expected $expected";cat "$w/error" "$w/report";exit 1; }
 sh "$scripts/policy/format.sh" validate "$w/report"
 assert_result "$verdict" "$w/report"
}
run 0 not-applicable
mkdir -p "$r/upstream tree/subdir" "$r/components/upstream" "$r/upstream-tools"
printf 'immutable upstream\n' > "$r/upstream tree/subdir/source"
ln -s subdir/source "$r/upstream tree/alias"
printf 'authored sibling\n' > "$r/upstream-tools/source"
printf '\n## Conformance deviations\n- vendored:upstream tree: upstream: immutable upstream snapshot\n' >> "$r/INGREDIENTS.md"
hash=$(sh "$scripts/policy/tree-digest.sh" "$r/upstream tree")
printf 'TREE_SHA256=%s\nTREE_FORMAT=shipyard-tree/v1\n' "$hash" > "$r/components/upstream/version"
git -C "$r" add .

run 0 pass
sh "$scripts/policy/snapshot.sh" --root "$r" --write-export "$w/snapshot"
run 0 pass --export-manifest "$w/snapshot"
printf 'local change\n' >> "$r/upstream tree/subdir/source"
run 2 blocked
sh "$scripts/policy/rules/ownership.sh" vendored-tree-immutable --root "$r" --snapshot "$w/snapshot" --kind product > "$w/stale"
assert_result blocked "$w/stale"
printf 'immutable upstream\n' > "$r/upstream tree/subdir/source"
printf '/upstream tree/hidden\n' >> "$r/.gitignore"
printf 'ignored upstream member\n' > "$r/upstream tree/hidden"
run 2 blocked
rm "$r/upstream tree/hidden"
printf 'TREE_SHA256=%s\nTREE_FORMAT=unsupported\n' "$hash" > "$r/components/upstream/version"
run 2 blocked
printf 'PASS: policy-vendored-immutability\n'
