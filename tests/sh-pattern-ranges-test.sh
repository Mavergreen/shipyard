#!/bin/sh
# platform: host-agnostic
# spec: shipyard QUEUE 408, ruled 2026-12-26 -- no shell pattern in scripts/ or .github/ holds a letter range other than a-z and A-Z together: a
#       range of one case ([a-z], [!A-Z_]) or part of one ([0-9a-f]) is spelled out ([!0123456789abcdef]). Shell
#       patterns are case arms (one per line, after "in" or after ";;", alternatives with |), ${x#..}, ${x##..},
#       ${x%..}, ${x%%..}, ${x/../}, ${x//../} and [[ x = .. ]], negated with ! or ^, in every file there, whatever
#       its name. Each form is proved on a fixture before the tree is scanned. The scripts that spell letters out cite
#       this file.
# platform: bash 3.2's /bin/sh matches a range in a shell pattern by the locale's collation. On macOS 27 under
#           en_US.UTF-8 (measured 2026-12-26), B and b both fall in [a-z] and in [A-Z], and A to E pass [!0-9a-f]. On
#           10.9 en_US.UTF-8 collates as ASCII (its LC_COLLATE is la_LN.US-ASCII); cs_CZ, sk_SK and et_EE show the
#           hazard there (coordinator, measured on 10.9.5, 2026-12-26).
# platform: grep and sed match B in [a-z] under cs_CZ on 10.9, though awk does not; on macOS 27 none of the three
#           does, under en_US.UTF-8 or cs_CZ.UTF-8 (measured 2026-12-26). Their brackets are not scanned here.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/sh-ranges.XXXXXX")"; trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: sh-pattern-ranges: $*"; exit 1; }

scan() {
  LC_ALL=C awk '
    function check(region,   b, rest, r, both) {
      rest = region
      while (match(rest, /\[[!^]?\]?[^]]*\]/)) {
        b = substr(rest, RSTART, RLENGTH); rest = substr(rest, RSTART + RLENGTH)
        both = (index(b, "a-z") > 0 && index(b, "A-Z") > 0)
        r = b; gsub(/a-z|A-Z/, "", r)
        if (r ~ /[A-Za-z]-[A-Za-z]/ || (!both && b ~ /a-z|A-Z/)) print FILENAME ":" FNR ": " b
      }
    }
    /^[ \t]*#/ { next }
    { l = $0
      s = l
      if (match(s, /^[ \t]*\(?[^ \t()]+\)/)) check(substr(s, RSTART, RLENGTH))
      s = l
      while (match(s, /[ \t]in[ \t]+\(?[^ \t()]+\)/)) { m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH); check(m) }
      s = l
      while (match(s, /;;&?[ \t]*\(?[^ \t()]+\)/)) { m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH); check(m) }
      s = l
      while (match(s, /\$\{[A-Za-z_0-9@*#?]+(##?|%%?|\/\/?)[^}]*\}/)) { m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH); check(m) }
      s = l
      while (match(s, /(==|!=|[ \t]=)[ \t]+[^ \t]+[ \t]*\]\]/)) { m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH); check(m) }
    }' "$@"
}

n=0
while IFS= read -r line; do
  n=$((n + 1)); kind="${line%%	*}"; text="${line#*	}"
  printf '%s\n' "$text" > "$T/f$n"
  got="$(scan "$T/f$n")"
  case "$kind" in
    bad) [ -n "$got" ] || fail "missed: $text" ;;
    good) [ -z "$got" ] || fail "flagged a safe form: $got" ;;
  esac
done <<'FORMS'
bad	case "$x" in [a-z]*) echo ;; esac
bad	case "$x" in *[a-z]*) echo ;; esac
bad	case "$x" in foo|[a-z]*) echo ;; esac
bad	    foo|*[!0-9a-f]*) echo ;;
bad	    ''|*[!A-Z_]*) exit 1 ;;
bad	  [0-9a-f]*) ok ;;
bad	    ;; [^a-z]*) no ;;
bad	y="${x#[a-z]}"
bad	y="${x##*[!a-z]}"
bad	y="${x%[A-Z]*}"
bad	y="${x//[a-z]/}"
bad	y="${x/[!0-9a-f]/}"
bad	[[ $x == *[a-z]* ]] && echo
bad	case "$x" in [A-Za-f]*) echo ;; esac
good	case "$x" in *[!abcdefghijklmnopqrstuvwxyz0123456789-]*) echo ;; esac
good	case "$x" in *[!0123456789abcdef]*|'') echo ;; esac
good	case "$x" in *[!A-Za-z0-9._-]*) echo ;; esac
good	y="$(printf '%s' "$x" | tr 'a-z' 'A-Z')"
good	printf '%s\n' "$x" | grep -q '^[a-z][a-z0-9-]*$' || exit 1
good	sed -n 's/^\([0-9a-f]*\) .*/\1/p' "$f"
good	awk '/^[a-z]+$/ { print }' "$f"
good	# case "$x" in [a-z]*) a comment ;;
FORMS

bad="$(find "$ROOT/scripts" "$ROOT/.github" -type f ! -name '*.py' ! -name '*.md' -exec grep -Il . {} + \
  | while IFS= read -r f; do scan "$f"; done | sed "s|^$ROOT/||")"
[ -z "$bad" ] || { printf '%s\n' "$bad"
  fail "a shell pattern holds a letter range other than a-z and A-Z together; spell its letters out (tests/sh-pattern-ranges-test.sh)"; }
echo "PASS: sh-pattern-ranges"
