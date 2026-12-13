#!/bin/sh
# platform: host-agnostic
# spec: scripts/release-notes-entries.sh -- a release's notes are the entries under next/ added since
#       the previous release tag, so branches in flight never name the version they will ship as.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
E="$here/../scripts/release-notes-entries.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/notes-entries.XXXXXX")"; trap 'rm -rf "$work"' EXIT
fails=0
R="$work/r"
mkdir -p "$R" && (cd "$R" && git init -q -b main . && git config user.email t@example.com && git config user.name tester) || exit 1
put() {  # $1 = path under release-notes/next/, $2 = its text; committed
  mkdir -p "$(dirname "$R/release-notes/next/$1")"
  printf '%s\n' "$2" > "$R/release-notes/next/$1"
  (cd "$R" && git add -A && git commit -qm "$1") || exit 1
}
want() {  # $1 = what it proves, $2 = expected output, further args to the script
  _what="$1"; _want="$2"; shift 2
  _rc=0; _got="$(sh "$E" --root "$R" --notes release-notes "$@" 2>"$work/err")" || _rc=$?
  if [ "$_rc" = 0 ] && [ "$_got" = "$_want" ]; then echo "PASS $_what"; else
    echo "FAIL $_what: want '$(printf '%s' "$_want" | tr '\n' ' ')', got exit $_rc '$(printf '%s' "$_got" | tr '\n' ' ')'"; sed 's/^/    | /' "$work/err"; fails=$((fails + 1)); fi
}
refuses() {  # $1 = what it proves, $2 = text the complaint contains, further args
  _what="$1"; _says="$2"; shift 2
  _rc=0; sh "$E" --root "$R" --notes release-notes "$@" >/dev/null 2>"$work/err" || _rc=$?
  if [ "$_rc" = 1 ] && grep -qF -- "$_says" "$work/err"; then echo "PASS $_what"; else
    echo "FAIL $_what: want exit 1 saying '$_says', got exit $_rc"; sed 's/^/    | /' "$work/err"; fails=$((fails + 1)); fi
}

printf 'x\n' > "$R/README.md"; (cd "$R" && git add -A && git commit -qm init) || exit 1
want "no next/ and no previous tag: no entries" "" --base "" --rev HEAD
put changes/first "First change."
want "a first release takes every entry" "changes/first" --base "" --rev HEAD
(cd "$R" && git tag v1.0.1) || exit 1
want "right after a release, nothing is new" "" --base v1.0.1 --rev HEAD
put changes/from-branch-a "A change."
put changes/from-branch-b "Another change."
want "two branches' entries ship in the one release" "changes/from-branch-a
changes/from-branch-b" --base v1.0.1 --rev HEAD
put kind "minor"
put rebuild "Rebuild everything."
put requires/zlib "1.3"
want "kind, rebuild and requires ship when added" "changes/from-branch-a
changes/from-branch-b
kind
rebuild
requires/zlib" --base v1.0.1 --rev HEAD
(cd "$R" && git tag v1.1.0) || exit 1
want "a minted tag reads its own entries at its own commit" "changes/from-branch-a
changes/from-branch-b
kind
rebuild
requires/zlib" --base v1.0.1 --rev v1.1.0
want "shipped entries never ship again" "" --base v1.1.0 --rev HEAD
put kind "patch"
want "a kind changed since the last release is this release's" "kind" --base v1.1.0 --rev HEAD
put changes/first "First change, reworded."
refuses "an entry already shipped, edited, is refused" "changes/first shipped in an earlier release" --base v1.1.0 --rev HEAD
(cd "$R" && git rm -q release-notes/next/changes/first && git commit -qm drop) || exit 1
want "deleting a shipped entry is not an entry" "kind" --base v1.1.0 --rev HEAD
want "--shipped lists what is still there from earlier releases" "changes/from-branch-a
changes/from-branch-b
rebuild
requires/zlib" --shipped --base v1.1.0 --rev HEAD

# spec: SKILL.md "Release notes" -- kind, rebuild and requires repeat when a commit since the tag touched them
(cd "$R" && git tag v1.1.1) || exit 1
want "a kind, rebuild and requires no commit since the tag touched do not ship" "" --base v1.1.1 --rev HEAD
(cd "$R" && git rm -q release-notes/next/kind release-notes/next/rebuild release-notes/next/requires/zlib && git commit -qm shipped) || exit 1
put kind "patch"
put rebuild "Rebuild everything."
put requires/zlib "1.3"
want "removed and added back unchanged, they ship again" "kind
rebuild
requires/zlib" --base v1.1.1 --rev HEAD
want "--shipped leaves them out" "changes/from-branch-a
changes/from-branch-b" --shipped --base v1.1.1 --rev HEAD
(cd "$R" && git tag v1.1.2) || exit 1
want "and stop shipping once the next tag holds them" "" --base v1.1.2 --rev HEAD

mkdir -p "$R/release-notes/widget/next/changes" && printf 'Nested.\n' > "$R/release-notes/widget/next/changes/nested"
(cd "$R" && git add -A && git commit -qm nested) || exit 1
_rc=0; _got="$(sh "$E" --root "$R" --notes release-notes/widget --base v1.1.0 --rev HEAD)" || _rc=$?
if [ "$_rc" = 0 ] && [ "$_got" = "changes/nested" ]; then echo "PASS a product's nested notes tree"; else
  echo "FAIL a product's nested notes tree: exit $_rc, got '$_got'"; fails=$((fails + 1)); fi

_rc=0; sh "$E" --root "$R" --notes release-notes --base nope --rev HEAD >/dev/null 2>&1 || _rc=$?
if [ "$_rc" = 2 ]; then echo "PASS an unknown base is a usage error"; else echo "FAIL an unknown base: exit $_rc, want 2"; fails=$((fails + 1)); fi

[ "$fails" = 0 ] || { echo "release-notes-entries-test: $fails failed"; exit 1; }
echo "release-notes-entries-test: ok"
