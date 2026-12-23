#!/bin/sh
# platform: host-agnostic
# spec: QUEUE 361 -- prune-shipped-notes.sh removes from the index exactly the release-notes entries
#       fleet's notes-shipped counts as shipped: tracked, under a release-notes .../next/, and present
#       in the newest tag HEAD reaches. The pinned fleet's own finding is the reference list.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/prune-shipped-notes.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/prune-shipped-notes-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fails=0
fail() { echo "FAIL $1"; [ -z "${2:-}" ] || printf '%s\n' "$2" | sed 's/^/    | /'; fails=$((fails + 1)); }
pass() { echo "PASS $1"; }
g() { git -C "$r" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false -c tag.gpgsign=false "$@"; }
repo() {
  r="$w/$1"; rm -rf "$r"; mkdir -p "$r"; git -C "$r" init -q
}
add() { mkdir -p "$r/$(dirname "$1")"; echo "$2" > "$r/$1"; g add "$1"; }

repo notag
add release-notes/next/changes/a "A thing changed."
g commit -qm one
rc=0; out="$(cd "$r" && sh "$S" 2>&1)" || rc=$?
if [ "$rc" -eq 0 ] && [ -z "$(cd "$r" && git ls-files --deleted; git diff --cached --name-only)" ] && [ -f "$r/release-notes/next/changes/a" ]; then
  pass "no tag: nothing pruned"
else fail "no tag must prune nothing and exit 0: exit $rc" "$out"; fi

repo basic
add release-notes/next/changes/a "A thing changed."
add release-notes/next/changes/b "B thing changed."
add release-notes/next/kind patch
add release-notes/notice "Standing notice."
add release-notes/v1.0.1/changes/x "History."
add release-notes/sub/next/changes/s "Sub thing changed."
g commit -qm one; g tag v1.0.1
add release-notes/next/changes/c "C thing changed."
g commit -qm two
echo "untracked" > "$r/release-notes/next/changes/u"
rc=0; out="$(cd "$r" && sh "$S" --dry-run 2>&1)" || rc=$?
want="release-notes/next/changes/a
release-notes/next/changes/b
release-notes/next/kind
release-notes/sub/next/changes/s"
if [ "$rc" -eq 0 ] && [ "$out" = "$want" ]; then pass "--dry-run lists exactly the shipped entries"
else fail "--dry-run must list the shipped next/ entries: exit $rc" "$out"; fi
[ -z "$(cd "$r" && git diff --cached --name-only)" ] && [ -f "$r/release-notes/next/changes/a" ] \
  && pass "--dry-run changes nothing" || fail "--dry-run must change nothing"
rc=0; out="$(sh "$S" "$r" 2>&1)" || rc=$?
staged="$(cd "$r" && git diff --cached --name-only --diff-filter=D)"
if [ "$rc" -eq 0 ] && [ "$out" = "$want" ] && [ "$staged" = "$want" ] && [ ! -e "$r/release-notes/next/changes/a" ]; then
  pass "DIR argument: shipped entries are git rm'd and named"
else fail "the shipped entries must be removed and staged: exit $rc" "$out
staged: $staged"; fi
for keep in release-notes/next/changes/c release-notes/next/changes/u release-notes/notice release-notes/v1.0.1/changes/x; do
  [ -f "$r/$keep" ] || fail "$keep must stay"
done
[ -z "$(cd "$r" && git diff --cached --name-only --diff-filter=AM)" ] || fail "only deletions may be staged"
rc=0; out="$(cd "$r" && sh "$S" 2>&1)" || rc=$?
[ "$rc" -eq 0 ] && [ -z "$out" ] && pass "a second run prunes nothing" || fail "a second run must print nothing: exit $rc" "$out"

repo branchtag
add release-notes/next/changes/a "A thing changed."
g commit -qm one; g tag v1.0.1
g checkout -q -b side
add release-notes/next/changes/b "B thing changed."
GIT_COMMITTER_DATE='2030-01-01T00:00:00Z' g commit -qm two; g tag v1.0.2
g checkout -q -
rc=0; out="$(cd "$r" && sh "$S" --dry-run 2>&1)" || rc=$?
[ "$rc" -eq 0 ] && [ "$out" = "release-notes/next/changes/a" ] && pass "only the tag HEAD reaches counts" \
  || fail "a tag HEAD does not reach must not count: exit $rc" "$out"

rc=0; out="$(sh "$S" --bogus 2>&1)" || rc=$?
[ "$rc" -eq 2 ] && pass "an unknown option is a usage error" || fail "an unknown option must exit 2: exit $rc" "$out"
rc=0; out="$(sh "$S" "$w/absent" 2>&1)" || rc=$?
[ "$rc" -eq 1 ] && pass "a directory that is not a git work tree fails" || fail "a non-repo must exit 1: exit $rc" "$out"

repo fleet
i=0; while [ "$i" -lt 22 ]; do add "release-notes/next/changes/e$i" "Entry $i changed."; i=$((i + 1)); done
add release-notes/next/kind patch
g commit -qm one; g tag v1.0.1
add release-notes/next/changes/fresh "Fresh thing changed."
g commit -qm two
F=""; F="$(sh "$here/../scripts/fetch_fleet.sh" "$here/../components/fleet" 2>/dev/null)" || F=""
if [ -z "$F" ]; then
  fail "the pinned mavergreen-fleet cannot be had, so the reference list cannot be read"
else
  ref="$(cd "$r" && "$F" check --rule notes-shipped . 2>&1 | sed -n 's/.*shipped are still here (\(.*\)), more than.*/\1/p' | tr ',' '\n' | sed 's/^ *//; s|^|release-notes/next/|' | sort)"
  mine="$(cd "$r" && sh "$S" --dry-run | sort)"
  if [ -n "$ref" ] && [ "$ref" = "$mine" ]; then pass "the list equals the pinned fleet's notes-shipped list"
  else fail "the list must equal fleet's notes-shipped list" "fleet:
$ref
script:
$mine"; fi
fi

[ "$fails" -eq 0 ] || { echo "$fails failure(s)"; exit 1; }
echo "PASS: prune-shipped-notes"
