#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/snapshot.sh -- unsupported newline-bearing link targets are rejected consistently; native readlink display formatting cannot normalize source identity.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-link-target.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
ln -s 'missing %25 target' "$r/link";git -C "$r" add link
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/plain"
awk -F '\t' '$1=="subject" && $2=="link" && $3=="symlink" && $6=="missing %2525 target" {n++} END{exit n!=1}' "$w/plain" || { echo 'FAIL: ordinary target bytes changed';exit 1; }
for suffix in one two;do
 case "$suffix" in
  one)target='missing %25 target
';;
  two)target='missing %25 target

';;
 esac
 rm "$r/link";ln -s "$target" "$r/link"
 rc=0;sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$suffix" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/$suffix" ] || { echo "FAIL: $suffix newline target returned $rc, want 2 without output";exit 1; }
done
printf 'PASS: policy-symlink-target\n'
