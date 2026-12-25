#!/bin/sh
# platform: host-agnostic
# spec: SKILL.md "A release is a declared state, not an event" -- a publish whose main has moved on
#       with a workflow change leaves the release to main's newer run instead of a 403.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/publish-superseded.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/publish-superseded-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
GIT_CEILING_DIRECTORIES="$w"; export GIT_CEILING_DIRECTORIES

git init -q -b main "$w/origin"
O="$w/origin"
git -C "$O" config user.email t@example.com; git -C "$O" config user.name tester; git -C "$O" config commit.gpgsign false
commit() { mkdir -p "$(dirname "$O/$1")"; echo "$2" > "$O/$1"; git -C "$O" add -A; git -C "$O" commit -qm "$1"; git -C "$O" rev-parse HEAD; }
commit src/a.c 1 >/dev/null
old="$(commit .github/workflows/release.yml one)"
git clone -q "$O" "$w/caller"

want() {   # $1 = superseded=yes|no, $2 = text stderr must contain (or ""), $3 = what it proves; rest: args
  _want="$1"; _text="$2"; _why="$3"; shift 3
  _rc=0; sh "$S" "$@" >"$w/out" 2>"$w/err" || _rc=$?
  [ "$_rc" = 0 ] && [ "$(cat "$w/out")" = "$_want" ] || { echo "FAIL: $_why: want $_want, got exit $_rc"; cat "$w/out" "$w/err"; exit 1; }
  [ -z "$_text" ] || grep -qF -- "$_text" "$w/err" || { echo "FAIL: $_why: stderr lacks '$_text'"; cat "$w/err"; exit 1; }
}

want superseded=no "" "main is the commit itself" "$old" "file://$O" --root "$w/caller"
commit src/a.c 2 >/dev/null
want superseded=no "" "main moved on without a workflow change" "$old" "file://$O" --root "$w/caller"
new="$(commit .github/workflows/release.yml two)"
want superseded=yes "whose .github/workflows/ differs from $old's, so GitHub would refuse this tag (403)" \
  "main moved on with a workflow change" "$old" "file://$O" --root "$w/caller"
git -C "$w/caller" fetch -q origin
want superseded=no "" "the newer commit itself is current" "$new" "file://$O" --root "$w/caller"
commit .github/workflows/release.yml one >/dev/null
want superseded=no "" "workflows back to the commit's: the tag is allowed" "$old" "file://$O" --root "$w/caller"
want superseded=no "could not fetch main from file://$w/nowhere" "an unreachable main lets the publish try" \
  "$old" "file://$w/nowhere" --root "$w/caller"
_rc=0; sh "$S" 0000000000000000000000000000000000000000 "file://$O" --root "$w/caller" >/dev/null 2>&1 || _rc=$?
[ "$_rc" = 2 ] || { echo "FAIL: an unknown SHA is a checkout error, got exit $_rc"; exit 1; }
_rc=0; sh "$S" "$old" >/dev/null 2>&1 || _rc=$?
[ "$_rc" = 2 ] || { echo "FAIL: a missing REPO_URL is a usage error, got exit $_rc"; exit 1; }

python3 - "$here/../.github/workflows/publish-release.yml" <<'PY'
import sys, yaml
steps = []
for job in yaml.safe_load(open(sys.argv[1]))["jobs"].values():
    steps += job.get("steps") or []
guard = [i for i, s in enumerate(steps) if "publish-superseded.sh" in (s.get("run") or "")]
pubs = [i for i, s in enumerate(steps) if "publish-own-release.sh" in (s.get("run") or "")]
if len(guard) != 1:
    print("FAIL: want one step running publish-superseded.sh, got %d" % len(guard)); sys.exit(1)
g = steps[guard[0]]
if guard[0] > pubs[0]:
    print("FAIL: the superseded check runs after the first publish"); sys.exit(1)
if ">> \"$GITHUB_OUTPUT\"" not in g["run"]:
    print("FAIL: the superseded check does not hand its answer to later steps"); sys.exit(1)
first = steps[pubs[0]]
if "steps.%s.outputs.superseded != 'yes'" % g.get("id") not in str(first.get("if", "")):
    print("FAIL: the first publish does not wait on the superseded check: if: %r" % first.get("if")); sys.exit(1)
PY
echo "PASS: publish-superseded"
