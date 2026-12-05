#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/ownership.sh -- checkout reports fresh source-bound ownership of pinned upstream trees.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-vendored-immutability.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo;scripts=$here/scripts
policy_fixture "$r"

assert_result() {
 awk -F '\t' -v verdict="$1" -v id="${3:-vendored-tree-immutable}" '$1=="result" && $2==id {n++;if($3==verdict)found=1} END{exit !(n==1 && found)}' "$2" ||
  { echo "FAIL: missing ${3:-vendored-tree-immutable} $1";cat "$2";exit 1; }
}
run() {
 expected=$1;verdict=$2;declaration=$3;shift 3
 rc=0;sh "$scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $verdict exited $rc, expected $expected";cat "$w/error" "$w/report";exit 1; }
 sh "$scripts/policy/format.sh" validate "$w/report"
 assert_result "$verdict" "$w/report"
 assert_result "$verdict" "$w/report" vendored-tree-scan-exclusion
 assert_result "$declaration" "$w/report" vendored-tree-declaration
}
run 0 not-applicable not-applicable
mkdir -p "$r/upstream tree/subdir" "$r/components/upstream" "$r/upstream-tools"
printf 'immutable upstream\n' > "$r/upstream tree/subdir/source"
ln -s subdir/source "$r/upstream tree/alias"
printf 'authored sibling\n' > "$r/upstream-tools/source"
printf '\n## Conformance deviations\n- vendored:upstream tree: upstream: immutable upstream snapshot\n' >> "$r/INGREDIENTS.md"
hash=$(sh "$scripts/policy/tree-digest.sh" "$r/upstream tree")
printf 'TREE_SHA256=%s\nTREE_FORMAT=shipyard-tree/v1\n' "$hash" > "$r/components/upstream/version"
git -C "$r" add .

run 0 pass pass
sh "$scripts/policy/snapshot.sh" --root "$r" --write-export "$w/snapshot"
run 0 pass pass --export-manifest "$w/snapshot"
printf 'local change\n' >> "$r/upstream tree/subdir/source"
run 2 blocked pass
sh "$scripts/policy/rules/ownership.sh" vendored-tree-immutable --root "$r" --snapshot "$w/snapshot" --kind product > "$w/stale"
assert_result blocked "$w/stale"
printf 'immutable upstream\n' > "$r/upstream tree/subdir/source"
printf '/upstream tree/hidden\n' >> "$r/.gitignore"
printf 'ignored upstream member\n' > "$r/upstream tree/hidden"
run 2 blocked pass
rm "$r/upstream tree/hidden"
printf 'TREE_SHA256=%s\nTREE_FORMAT=unsupported\n' "$hash" > "$r/components/upstream/version"
run 2 blocked fail
printf 'TREE_SHA256=%s\nTREE_FORMAT=shipyard-tree/v1\n' "$hash" > "$r/components/upstream/version"
git -C "$r" mv 'upstream tree' 'other tree'
run 2 blocked fail
git -C "$r" mv 'other tree' 'upstream tree'
git -C "$r" rm --cached -f components/upstream/version >/dev/null
run 2 blocked fail
printf 'PASS: policy-vendored-immutability\n'
