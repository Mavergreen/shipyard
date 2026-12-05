#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/registry-no-new-cross.md -- the adopted allowance shrinks in complete first-parent history and in the frozen checkout.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-registry-retirement.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
anchor=1f102bde3b05be8bdac71853776788b67f596337
git init -q "$r"
git -C "$r" config user.name 'Policy fixture'
git -C "$r" config user.email 'policy@example.invalid'
git -C "$r" fetch --quiet --depth 1 --no-tags "$here" "$anchor"
git -C "$r" checkout -q -b registry-history FETCH_HEAD
names=$r/scripts/product-names
retiring=$r/scripts/retiring-cross-names
cp "$names" "$w/original-names"
cp "$retiring" "$w/original-retiring"
retire() {
 awk '$1!="go126-cross"' "$w/original-names" > "$names"
 awk '$1!="go126-cross"' "$w/original-retiring" > "$retiring"
}
run() {
 rm -f "$w/source"
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
 sh "$here/scripts/policy/rules/registry-retirement.sh" registry-no-new-cross --root "$r" --snapshot "$w/source" --kind product > "$w/report"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v want="$1" '$1=="result" && $2=="registry-no-new-cross" {n++;actual=$3} END{exit !(n==1 && actual==want)}' "$w/report" || {
  printf 'FAIL: registry retirement expected %s\n' "$1" >&2;cat "$w/report" >&2;exit 1;
 }
}
run pass
retire
cp "$w/original-retiring" "$retiring"
run fail
retire
run pass
git -C "$r" commit -qam 'Retire registered cross product in both files'
cp "$w/original-names" "$names"
cp "$w/original-retiring" "$retiring"
run fail
retire
# spec: scripts/policy/rules/product-registry.sh -- a merge tree can reintroduce a retired row even when identical to its second parent.
git -C "$r" checkout -qb topic
git -C "$r" checkout "$anchor" -- scripts/product-names scripts/retiring-cross-names
git -C "$r" commit -qm 'Restore removed cross product on topic branch'
git -C "$r" checkout -q registry-history
git -C "$r" merge -q --no-ff --no-edit topic
retire
git -C "$r" commit -qam 'Remove cross product again'
run fail
# spec: scripts/policy/git-read.sh -- the required worktree cannot substitute for the missing adoption history.
original=$r
r=$w/shallow
git clone -q --depth 1 "file://$original" "$r"
run blocked
printf 'PASS: policy-registry-retirement\n'
