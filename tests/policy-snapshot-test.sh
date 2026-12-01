#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/snapshot.sh -- complete source subjects and verified export mode.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-snapshot.XXXXXX")"; trap 'rm -rf "$w"' EXIT
S="$here/scripts/policy/snapshot.sh"
fail() { printf 'FAIL: policy-snapshot: %s\n' "$*" >&2; exit 1; }
run() {
 want=$1; shift; rc=0
 sh "$S" "$@" > "$w/stdout" 2> "$w/stderr" || rc=$?
 [ "$rc" = "$want" ] || fail "exit $rc, want $want: $(cat "$w/stderr")"
}
policy_fixture "$w/repo space"
r="$w/repo space"
printf 'dash\n' > "$r/-argument"
printf 'hello\n' > "$r/a file%name"
printf 'unicode\n' > "$r/café"
mkdir -p "$r/.superpowers" "$r/ignored-work"
printf 'scratch\n' > "$r/.superpowers/no"
printf 'scratch\n' > "$r/ignored-work/no"
printf 'sidecar\n' > "$r/._checkout"
run 0 --root "$r" --out "$w/snapshot"
grep -q 'a file%25name' "$w/snapshot" || fail 'space/percent path missing'
unicode_path="$(find "$r" -name 'caf*' -print)"
grep -qF "${unicode_path##*/}" "$w/snapshot" || fail 'actual Unicode directory-entry bytes missing'
if grep -q -e 'ignored-work/no' -e '.superpowers/no' -e '._checkout' "$w/snapshot"; then fail 'ignored work or sidecars leaked'; fi
printf 'changed\n' >> "$r/INGREDIENTS.md"
run 0 --root "$r" --out "$w/changed"
grep -q '^index-diff.*INGREDIENTS.md' "$w/changed" || fail 'index/worktree mismatch hidden'
run 0 --root "$r" --write-export "$w/export"
run 0 --root "$r" --export-manifest "$w/export" --out "$w/imported"
printf 'tamper\n' >> "$r/a file%name"
run 2 --root "$r" --export-manifest "$w/export" --out "$w/tampered"
[ ! -e "$w/tampered" ] || fail 'invalid import published an output'
rm "$r/INGREDIENTS.md"
run 2 --root "$r" --out "$w/deleted"
printf 'again\n' > "$r/INGREDIENTS.md"
nl='
'
printf 'odd\n' > "$r/a${nl}b"
run 2 --root "$r" --out "$w/control"
rm "$r/a${nl}b"
mkdir "$w/stub"
printf '#!/bin/sh\nexit 72\n' > "$w/stub/git"; chmod +x "$w/stub/git"
rc=0; PATH="$w/stub:$PATH" sh "$S" --root "$r" --out "$w/no-git" > /dev/null 2> "$w/stderr" || rc=$?
[ "$rc" = 2 ] || fail 'a nonworking git must block'
PATH="$w/stub:$PATH" sh "$S" --root "$r" --export-manifest "$w/export" --out "$w/no-git-import" > /dev/null 2>&1 && fail 'a tampered export must not pass even without git'
ln -s /nonexistent/outside "$r/safe-link"
run 0 --root "$r" --out "$w/link"
grep -q 'safe-link.*symlink' "$w/link" || fail 'symlink must be recorded without following target'
grep -q 'identity.*mode.*git' "$w/link" || fail 'Git snapshot must identify its source mode'
printf 'schema\tshipyard-policy/v1\nend\t0\n' > "$w/empty-export"
run 2 --root "$r" --export-manifest "$w/empty-export" --out "$w/empty-import"
run 2 --root "$r" --require ignored-work/no --out "$w/required-ignored"
grep -q "ignored reference" "$w/stderr" || fail "must diagnose ignored reference, not an unrecognized option"
run 0 --root "$r" --write-export "$w/fresh-export"
run 2 --root "$r" --export-manifest "$w/fresh-export" --require omitted-file --out "$w/export-required"
grep -q 'required reference' "$w/stderr" || fail 'export must check required membership'
mkdir "$w/faults"
printf '#!/bin/sh\nexit 0\n' > "$w/faults/shasum"; chmod +x "$w/faults/shasum"
rc=0; PATH="$w/faults:$PATH" sh "$S" --root "$r" --out "$w/empty-hash" > /dev/null 2> "$w/stderr" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/empty-hash" ] || fail 'empty-success digest producer must block without output'
rm "$w/faults/shasum"
printf '#!/bin/sh\nexit 0\n' > "$w/faults/stat"; chmod +x "$w/faults/stat"
rc=0; PATH="$w/faults:$PATH" sh "$S" --root "$r" --out "$w/empty-mode" > /dev/null 2> "$w/stderr" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/empty-mode" ] || fail 'empty-success mode producer must block without output'
printf 'PASS: policy-snapshot\n'
