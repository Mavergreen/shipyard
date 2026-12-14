#!/bin/sh
# platform: host-agnostic
#   usage: objc-refresh.sh --lock FILE --crate-sources DIR [--source-root DIR] [--sdk-root DIR] --base REF --out NEW_DIR
#                          REVIEWED=ARTIFACT...
#          Carries each schema-2 reviewed-evidence file REVIEWED (objc/<triple>/<name>-reviewed-evidence.json,
#          relative to the repo root, the working directory) to the crate versions FILE locks, with
#          `drydock-objc refresh` from the pinned Drydock (scripts/fetch_drydock.sh), ARTIFACT being the binary
#          its rows bind. Into NEW_DIR, which must not exist, it writes each refreshed file that differs from
#          REVIEWED at its own path, its report as <path>.report.json, lock.sha256 (FILE's SHA-256) and changed
#          (one "SHA-256  path" line, or "-  path" for a deletion, for every file the checkout changed since its
#          merge-base with REF): what objc-refresh-accept.sh checks before anything is committed. Each finding
#          of a review-needing refresh is an ::error:: line and a row of $GITHUB_STEP_SUMMARY's table.
#          Exit 0 every file carried (NEW_DIR may offer none), 1 one or more needs review (nothing is offered),
#          2 usage, 4 cannot refresh (including a Drydock without refresh).
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Renovate carries reviewed Objective-C evidence"
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
usage() { echo "usage: objc-refresh.sh --lock FILE --crate-sources DIR [--source-root DIR] [--sdk-root DIR] --base REF --out NEW_DIR REVIEWED=ARTIFACT..." >&2; exit 2; }
die() { echo "objc-refresh: $*" >&2; exit 4; }
LOCK=""; CRATES=""; SRC=""; SDK=""; BASE=""; OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --lock|--crate-sources|--source-root|--sdk-root|--base|--out) [ $# -ge 2 ] || usage ;;
  esac
  case "$1" in
    --lock) LOCK="$2"; shift 2 ;;
    --crate-sources) CRATES="$2"; shift 2 ;;
    --source-root) SRC="$2"; shift 2 ;;
    --sdk-root) SDK="$2"; shift 2 ;;
    --base) BASE="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --*) usage ;;
    *) break ;;
  esac
done
[ -n "$LOCK" ] && [ -n "$CRATES" ] && [ -n "$BASE" ] && [ -n "$OUT" ] && [ $# -ge 1 ] || usage
for p in "$@"; do
  case "$p" in *=*) : ;; *) usage ;; esac
  case "${p%%=*}" in objc/*/*/*|objc/*/*-reviewed-evidence.json) : ;; *) usage ;; esac
  case "${p%%=*}" in objc/*/*/*) usage ;; esac
done
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || usage
[ -f "$LOCK" ] || die "no lock at $LOCK"
mb=$(git merge-base "$BASE" HEAD 2>/dev/null) || die "no merge-base with $BASE: fetch it first"
D=$(sh "$HERE/fetch_drydock.sh" "$HERE/../components/drydock") || die "the pinned Drydock could not be had"
"$D/bin/drydock-objc" refresh >/dev/null 2>&1 && : ; rc=$?
[ "$rc" = 2 ] || die "the pinned Drydock has no refresh (v0.13.0 or later)"

mkdir -p "$OUT"
shasum -a 256 "$LOCK" | cut -c1-64 > "$OUT/lock.sha256"
git diff --name-only --no-renames "$mb" HEAD | while IFS= read -r f; do
  if [ -f "$f" ]; then printf '%s  %s\n' "$(shasum -a 256 "$f" | cut -c1-64)" "$f"; else printf -- '-  %s\n' "$f"; fi
done > "$OUT/changed"

sum="${GITHUB_STEP_SUMMARY:-/dev/null}"
worst=0
for p in "$@"; do
  r="${p%%=*}"; a="${p#*=}"
  [ -f "$r" ] || die "no reviewed evidence at $r"
  [ -f "$a" ] || die "no artifact at $a"
  mkdir -p "$OUT/$(dirname "$r")"
  set -- --reviewed "$r" --lock "$LOCK" --crate-sources "$CRATES"
  [ -z "$SRC" ] || set -- "$@" --source-root "$SRC"
  [ -z "$SDK" ] || set -- "$@" --sdk-root "$SDK"
  rc=0; "$D/bin/drydock-objc" refresh "$@" --artifact "$a" --output "$OUT/$r" --report "$OUT/$r.report.json" || rc=$?
  case "$rc" in
    0) if cmp -s "$r" "$OUT/$r"; then rm -f "$OUT/$r" "$OUT/$r.report.json"; echo "objc-refresh: $r: nothing moved"
       else echo "objc-refresh: $r: carried"; fi ;;
    1) worst=1
       echo "### $r needs review" >> "$sum"
       echo "| kind | row | old | new |" >> "$sum"; echo "|---|---|---|---|" >> "$sum"
       python3 -I - "$OUT/$r.report.json" "$r" "$sum" <<'PY'
import json, sys
rep, r, sm = json.load(open(sys.argv[1])), sys.argv[2], open(sys.argv[3], "a")
for f in rep.get("findings", []):
    old, new = f.get("cite_old") or "", f.get("cite_new") or f.get("why") or ""
    print("::error file=%s::%s needs review: %s %s %s" % (r, f.get("row"), f.get("kind"), old, ("-> " + new) if new else ""))
    sm.write("| %s | %s | %s | %s |\n" % (f.get("kind"), f.get("row"), old, new))
PY
       ;;
    *) die "drydock-objc refresh exited $rc on $r" ;;
  esac
done
if [ "$worst" = 1 ]; then
  find "$OUT/objc" -name '*-reviewed-evidence.json' -exec rm -f {} + 2>/dev/null || :
  echo "objc-refresh: a cited file or a binding moved: review the summary's findings and refresh by hand" >&2
fi
exit "$worst"
