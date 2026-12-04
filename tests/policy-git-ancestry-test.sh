#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/git-read.sh -- lifecycle ancestry uses immutable commits and original offline object history, with distinct false and cannot-measure results.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-ancestry.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo;mkdir "$r";git -C "$r" init -q
commit() { git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid "$@"; }
printf 'first\n' > "$r/input";git -C "$r" add input;commit commit -qm first
a=$(git -C "$r" rev-parse HEAD)
printf 'second\n' > "$r/input";git -C "$r" add input;commit commit -qm second
b=$(git -C "$r" rev-parse HEAD)
printf 'third\n' > "$r/input";git -C "$r" add input;commit commit -qm third
d=$(git -C "$r" rev-parse HEAD)
reader=$here/scripts/policy/git-read.sh
query() {
 want=$1;shift;rc=0
 sh "$reader" "$r" "${verb:-ancestor}" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] && [ ! -s "$w/out" ] || { echo "FAIL: ancestor returned $rc, want $want";cat "$w/out" "$w/error";exit 1; }
}
query 0 "$a" "$b"
query 1 "$b" "$a"
query 0 "$a" "$a"
query 2 0000000000000000000000000000000000000000 "$b"
query 2 HEAD "$b"
query 2 --is-ancestor "$b"
query 2 "$a" "$b" extra
# spec: scripts/policy/git-read.sh -- Actual unguarded replacement proves a false ancestry answer is possible.
tree=$(git -C "$r" rev-parse HEAD^{tree})
c=$(printf 'orphan\n' | commit commit-tree "$tree")
# spec: scripts/lifecycle-preflight.sh -- a main update may fast-forward while introducing a new merge commit.
side=$(printf 'side\n' | commit commit-tree "$tree" -p "$a")
merged=$(printf 'merged\n' | commit commit-tree "$tree" -p "$b" -p "$side")
query 0 "$a" "$merged"
verb=linear-ancestor
query 0 "$a" "$b"
query 3 "$a" "$merged"
query 0 "$merged" "$merged"
query 1 "$b" "$a"
unset verb
git -C "$r" replace "$c" "$b"
git -C "$r" merge-base --is-ancestor "$a" "$c" || { echo 'FAIL: replacement control did not forge ancestry';exit 1; }
query 1 "$a" "$c"
git -C "$r" replace -d "$c" > "$w/replace-out"
printf '%s %s\n' "$c" "$a" > "$r/.git/info/grafts"
git -C "$r" merge-base --is-ancestor "$a" "$c" > "$w/control-out" 2> "$w/control-error" || { echo 'FAIL: graft control did not forge ancestry';exit 1; }
query 1 "$a" "$c"
rm "$r/.git/info/grafts"
printf '%s\n' "$b" > "$r/.git/shallow"
rc=0;git -C "$r" merge-base --is-ancestor "$a" "$b" > "$w/control-out" 2> "$w/control-error" || rc=$?
[ "$rc" = 1 ] || { echo 'FAIL: shallow control did not truncate ancestry';exit 1; }
query 0 "$a" "$b"
prefix=$(printf '%s' "$b" | cut -c1-2);suffix=$(printf '%s' "$b" | cut -c3-)
[ -f "$r/.git/objects/$prefix/$suffix" ] || { echo 'FAIL: missing-object fixture requires loose commit';exit 1; }
rm "$r/.git/objects/$prefix/$suffix"
query 2 "$a" "$d"
query 2 "$b" "$d"
[ "$(git -C "$r" rev-parse HEAD)" = "$d" ] || { echo 'FAIL: ancestry reader moved HEAD';exit 1; }
printf 'PASS: policy-git-ancestry\n'
