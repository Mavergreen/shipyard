#!/bin/sh
# platform: host-agnostic
# spec: QUEUE 408 -- bash 3.2, /bin/sh on 10.9 and on macOS, matches a range in a shell pattern by the
#       locale's collation: under en_US.UTF-8, [!a-z0-9-] lets B through, and [!A-Z_] lets b through. No
#       shell pattern in scripts/ may hold a range of one case alone ([! starts a shell bracket only; awk,
#       grep and sed negate with ^, and read ranges as ASCII); a set of one case is spelled out instead.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
bad="$(find "$ROOT/scripts" -name '*.sh' -exec awk '
  /^[ \t]*#/ { next }
  { l = $0
    while (match(l, /\[![^] \t"'"'"']*\]/)) {
      b = substr(l, RSTART, RLENGTH); l = substr(l, RSTART + RLENGTH)
      if ((index(b, "a-z") > 0) != (index(b, "A-Z") > 0)) print FILENAME ":" FNR ": " b
    }
    if ($0 ~ /^[ \t]*(\(|\|)?[ \t]*\[(a-z|A-Z)[^]A-Za-z]*\][^)]*\)/ && !($0 ~ /\[[^]]*a-z[^]]*A-Z|\[[^]]*A-Z[^]]*a-z/)) print FILENAME ":" FNR ": " $0
  }' {} + | sed "s|^$ROOT/||")"
[ -z "$bad" ] || { printf '%s\n' "$bad"; echo "FAIL: sh-pattern-ranges: a shell pattern holds a range of one case; spell its letters out"; exit 1; }
# the hazard itself, where this host's /bin/sh shows it: say so, never fail on it
case B in [a-z]) echo "sh-pattern-ranges: this host's /bin/sh puts B in [a-z]" ;; esac
echo "PASS: sh-pattern-ranges"
