#!/bin/sh
# platform: host-agnostic
#   usage: ingredient-pins.sh [--own-upstream] [caller-workflow-path]
#          Prints this repo's build-ingredient pin paths, one per line. Source of truth is the
#          repo's OWN repackage caller: the paths it watches are the ingredient pins, minus
#          own-upstream-paths (a new upstream is not an ingredient). Deriving the list here instead
#          of maintaining a second copy is what makes the repackage trigger and the release notes
#          impossible to drift apart. Globs are expanded against tracked files, so 'components/**'
#          becomes real paths. A repo with no caller (no ingredients) prints nothing and exits 0.
#          own-upstream-paths entries come in the same two forms repackage-decision.sh understands:
#          a bare PATH excludes that whole file, and a "path:KEY" entry (the swift repos' shape:
#          every pin lives in one pins.env/build.sh, and only SWIFT_VERSION is their own upstream)
#          excludes just that KEY, printed here as "path:KEY" so ingredient-notes.sh can exclude the
#          same one key while still reporting the file's other, genuinely-ingredient keys.
#          --own-upstream prints those own-upstream-paths entries instead, one per line.
set -eu
OWN_ONLY=no; CALLER_ONLY=no
if [ "${1:-}" = --caller-only ]; then CALLER_ONLY=yes; shift; fi
if [ "${1:-}" = --own-upstream ]; then OWN_ONLY=yes; shift; fi
caller="${1:-.github/workflows/repackage-on-ingredient-bump.yml}"
# spec: tests/ingredient-pins-test.sh "declared state" -- INGREDIENTS.md's "## Declared state" names pins
#       too: every entry but `upstream` is an ingredient, and an upstream that is one KEY of a file prints that
#       file as "path:KEY", the caller's own-upstream form, so its other keys stay ingredients. While a repo
#       still has its repackage caller (being retired, QUEUE 230) the two lists are unioned, so retiring it
#       changes nothing until its wave commit moves any caller-only pin into the Declared state.
_ds=""; [ "$CALLER_ONLY" = yes ] || _ds="$(sh "$(cd "$(dirname "$0")" && pwd)/declared-state.sh" .)"
declared_pins() {
  _up="$(printf '%s\n' "$_ds" | awk -F'\t' '$1 == "upstream" { print $2 }')"
  if [ "$OWN_ONLY" = yes ]; then [ -z "$_up" ] || printf '%s\n' "$_up"; return 0; fi
  case "$_up" in *:*) _upfile="${_up%%:*}" ;; *) _upfile="$_up" ;; esac
  printf '%s\n' "$_ds" | awk -F'\t' -v up="$_up" -v upfile="$_upfile" '
    $1 == "upstream" { next }
    { p = $2; if (p ~ /:/) sub(/:[^:]*$/, "", p)
      if (p == upfile) { if (up ~ /:/) print up; next }
      print p }'
}
if [ -n "$_ds" ]; then
  # spec: tests/ingredient-pins-test.sh "declared state" -- a path the caller also lists prints once, the
  #       caller's path:KEY form winning over a bare path for the same file
  _own=""; [ "$OWN_ONLY" = no ] || _own=--own-upstream
  { declared_pins; [ ! -f "$caller" ] || sh "$0" --caller-only $_own "$caller"; } \
    | awk '{ f = $0; sub(/:.*/, "", f)
             if (!(f in val)) { ord[++n] = f; val[f] = $0 } else if ($0 ~ /:/) val[f] = $0 }
           END { for (i = 1; i <= n; i++) print val[ord[i]] }'
  exit 0
fi
[ -f "$caller" ] || exit 0

# spec: tests/ingredient-pins-test.sh -- both YAML forms the family uses: paths: ['a', 'b']  and
#       paths:\n  - a  # comment. \047 is a single quote (awk source can't hold one inside a
#       single-quoted shell argument).
patterns="$(awk '
  /^[[:space:]]*paths:[[:space:]]*\[/ {
    line = $0; sub(/^[^[]*\[/, "", line); sub(/\].*$/, "", line)
    n = split(line, a, ",")
    for (i = 1; i <= n; i++) { gsub(/[ \t\047"]/, "", a[i]); if (a[i] != "") print a[i] }
    next
  }
  /^[[:space:]]*paths:[[:space:]]*$/ { inblock = 1; next }
  inblock {
    if ($0 ~ /^[[:space:]]*-[[:space:]]*/) {
      v = $0; sub(/^[[:space:]]*-[[:space:]]*/, "", v); sub(/[[:space:]]*#.*$/, "", v)
      gsub(/[ \t\047"]/, "", v); if (v != "") print v
      next
    }
    inblock = 0
  }
' "$caller")"

# spec: tests/ingredient-pins-test.sh -- own-upstream-paths can be inline
#       ("own-upstream-paths: pins.env:SWIFT_VERSION") OR a YAML block scalar
#       ("own-upstream-paths: |\n  pins.env:SWIFT_VERSION\n  other.txt"); this hand-rolled reader
#       must resolve to the SAME token list a real YAML parser would, since repackage-decision.sh
#       gets the resolved value from GitHub Actions' own YAML engine, never this parse. A block
#       scalar ends at the first line whose indent is <= the block KEY's own indent, not at column 0
#       -- a sibling key under the same `with:` is itself indented, so terminating only on column 0
#       would swallow it into the token list.
own="$(awk '
  /^[[:space:]]*own-upstream-paths:[[:space:]]*[|>]/ {
    match($0, /^[[:space:]]*/); keyindent = RLENGTH
    inblock = 1
    next
  }
  /^[[:space:]]*own-upstream-paths:/ {
    v = $0
    sub(/^[[:space:]]*own-upstream-paths:[[:space:]]*/, "", v)
    sub(/[[:space:]]*#.*$/, "", v)
    print v
    next
  }
  inblock {
    if ($0 ~ /^[[:space:]]*$/) next
    match($0, /^[[:space:]]*/)
    if (RLENGTH <= keyindent) { inblock = 0 }
    else {
      v = $0
      sub(/^[[:space:]]+/, "", v)
      sub(/[[:space:]]*#.*$/, "", v)
      print v
      next
    }
  }
' "$caller" | tr -d '"'"'"'')"
if [ "$OWN_ONLY" = yes ]; then
  set -f; for o in $own; do printf '%s\n' "$o"; done
  exit 0
fi
[ -n "$patterns" ] || exit 0

# spec: tests/ingredient-pins-test.sh -- GitHub's '**' and sh's '*' both cross directory separators
#       in a case pattern, so '**' collapses to '*'. set -f is load-bearing: unquoted $patterns is
#       word-split AND pathname-expanded, so 'components/**' would silently become the DIRECTORY
#       names it matches on disk instead of staying a pattern; noglob leaves `case` matching
#       untouched, which is where globbing belongs here.
set -f
for f in $(git ls-files); do
  # spec: tests/ingredient-pins-test.sh -- as in GitHub's paths filter, the last pattern a file
  #       matches decides, and a '!' pattern excludes.
  watched=no
  for p in $patterns; do
    want=yes
    case "$p" in '!'*) want=no; p="${p#!}" ;; esac
    pat="$(printf '%s' "$p" | sed 's/\*\*/*/g')"
    # shellcheck disable=SC2254  # $pat is intentionally a glob
    case "$f" in
      $pat) watched=$want ;;
    esac
  done
  [ "$watched" = yes ] || continue
  excluded=no
  exclkey=""
  for o in $own; do
    case "$o" in
      *:*)
        ofile="${o%%:*}"; okey="${o##*:}"
        [ "$f" = "$ofile" ] && exclkey="$okey"
        ;;
      *)
        [ "$f" = "$o" ] && { excluded=yes; break; }
        ;;
    esac
  done
  if [ "$excluded" = yes ]; then
    :
  elif [ -n "$exclkey" ]; then
    printf '%s:%s\n' "$f" "$exclkey"
  else
    printf '%s\n' "$f"
  fi
done
