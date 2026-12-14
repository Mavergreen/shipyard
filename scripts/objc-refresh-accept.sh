#!/bin/sh
# platform: host-agnostic
#   usage: objc-refresh-accept.sh --base REF [--tracked-lock PATH] DIR
#          Whether the refreshed evidence objc-refresh.sh left in DIR may be committed to this checkout's branch.
#          Refuses unless every commit since the merge-base with REF is by renovate[bot] or
#          mavergreen-pins-bot[bot]; DIR/changed is what this checkout changed since then (so the lock was the
#          one the bump's tree defines); every offered file is an objc/<triple>/<name>-reviewed-evidence.json the
#          branch already has, schema 2, beside a schema-1 objc-refresh-report whose result is carried; and,
#          with --tracked-lock, every crate a report repinned is one whose version that lock's diff moved.
#          Prints each path to commit, one a line. Exit 0 accepted (perhaps nothing), 1 refused, 2 usage.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Renovate carries reviewed Objective-C evidence"
set -eu
usage() { echo "usage: objc-refresh-accept.sh --base REF [--tracked-lock PATH] DIR" >&2; exit 2; }
refuse() { echo "objc-refresh-accept: $*" >&2; exit 1; }
BASE=""; TLOCK=""
while [ $# -gt 0 ]; do
  case "$1" in
    --base) [ $# -ge 2 ] || usage; BASE="$2"; shift 2 ;;
    --tracked-lock) [ $# -ge 2 ] || usage; TLOCK="$2"; shift 2 ;;
    --*) usage ;;
    *) break ;;
  esac
done
[ -n "$BASE" ] && [ $# -eq 1 ] && [ -d "$1" ] || usage
DIR="$1"
mb=$(git merge-base "$BASE" HEAD 2>/dev/null) || refuse "no merge-base with $BASE"
other=$(git log --format='%an' "$mb..HEAD" | grep -vxF -e 'renovate[bot]' -e 'mavergreen-pins-bot[bot]' | head -1) || :
[ -z "$other" ] || refuse "a commit since $BASE is by $other, not Renovate or the pins bot"
[ -f "$DIR/changed" ] || refuse "$DIR has no changed list"
git diff --name-only --no-renames "$mb" HEAD | while IFS= read -r f; do
  if [ -f "$f" ]; then printf '%s  %s\n' "$(shasum -a 256 "$f" | cut -c1-64)" "$f"; else printf -- '-  %s\n' "$f"; fi
done > "$DIR/.changed-here"
cmp -s "$DIR/changed" "$DIR/.changed-here" || refuse "the refresh ran on another tree than this branch's: its changed files differ"
rm -f "$DIR/.changed-here"
moved=""
if [ -n "$TLOCK" ]; then
  moved="$DIR/.moved"
  { git show "$mb:$TLOCK" 2>/dev/null || :; } > "$DIR/.lock-old"
  python3 -I - "$DIR/.lock-old" "$TLOCK" > "$moved" <<'PY'
import sys, re
def pkgs(p):
    s, out, name = open(p).read() if p else "", set(), None
    for l in s.splitlines():
        m = re.match(r'^name = "(.*)"$', l)
        if m: name = m.group(1).replace("_", "-")
        m = re.match(r'^version = "(.*)"$', l)
        if m and name: out.add((name, m.group(1))); name = None
    return out
a, b = pkgs(sys.argv[1]), pkgs(sys.argv[2])
for n in sorted({n for n, _ in a ^ b}): print(n)
PY
fi
cd "$DIR"
find objc -type f -name '*.json' ! -name '*.report.json' 2>/dev/null | sort > .offered || :
cd - >/dev/null
python3 -I - "$DIR" "${moved:-}" <<'PY' || exit 1
import json, os, re, subprocess, sys
d, moved = sys.argv[1], sys.argv[2]
mv = set(open(moved).read().split()) if moved else None
for p in open(os.path.join(d, ".offered")).read().split():
    def refuse(m):
        sys.stderr.write("objc-refresh-accept: %s: %s\n" % (p, m)); sys.exit(1)
    if not re.fullmatch(r"objc/[^/]+/[^/]+-reviewed-evidence\.json", p): refuse("not a reviewed-evidence path")
    if subprocess.run(["git", "cat-file", "-e", "HEAD:" + p], capture_output=True).returncode: refuse("the branch has no such file")
    try:
        ev, rep = json.load(open(os.path.join(d, p))), json.load(open(os.path.join(d, p + ".report.json")))
    except (OSError, ValueError) as e: refuse("unreadable: %s" % e)
    if ev.get("schema") != 2: refuse("not schema-2 evidence")
    if rep.get("kind") != "objc-refresh-report" or rep.get("schema") != 1: refuse("no schema-1 objc-refresh-report beside it")
    if rep.get("result") != "carried" or rep.get("findings"): refuse("its report is not carried")
    if mv is not None:
        for r in rep.get("repinned", []):
            n = str(r.get("name", "")).replace("_", "-")
            if n not in mv: refuse("it repins %s, which the tracked lock's diff does not move" % n)
    print(p)
PY
