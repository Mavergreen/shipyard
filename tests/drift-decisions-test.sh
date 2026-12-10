#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
F="$here/../scripts/drift-decisions"
[ -f "$F" ] || { echo "FAIL: scripts/drift-decisions is missing"; exit 1; }
malformed() { awk '
  function realdate(d,   y, m, n, max) {
    if (d !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) return 0
    y = substr(d, 1, 4) + 0; m = substr(d, 6, 2) + 0; n = substr(d, 9, 2) + 0
    if (m < 1 || m > 12 || n < 1) return 0
    max = 31
    if (m == 4 || m == 6 || m == 9 || m == 11) max = 30
    if (m == 2) max = ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0) ? 29 : 28
    return n <= max
  }
  /^[ \t]*(#|$)/ { next }
  NF < 4 || $2 !~ /^(conform|declared|fine)$/ || !realdate($3) \
    || ($4 != "-" && $4 !~ /^[A-Za-z0-9._-]+(,[A-Za-z0-9._-]+)*$/) { print NR": "$0 }
' "$1"; }
work="$(mktemp -d "${TMPDIR:-/tmp}/drift-decisions-test.XXXXXX")"; trap 'rm -rf "$work"' EXIT
printf 'abc123 fine 2028-02-29 delta,echo a note\nabc123 declared 2026-12-09 -\n' > "$work/good"
[ -z "$(malformed "$work/good")" ] || { echo "FAIL: a well-formed line, a leap day and a '-' minority must parse"; exit 1; }
for l in 'abc123 fine 2026-02-31 -' 'abc123 fine 2026-02-29 -' 'abc123 fine 2026-04-31 -' 'abc123 maybe 2026-12-09 -' 'abc123 fine 2026-12-09' 'abc123 fine 2026-12-09 a,,b'; do
  printf '%s\n' "$l" > "$work/bad"
  [ -n "$(malformed "$work/bad")" ] || { echo "FAIL: '$l' must be refused: no such date, an unknown value, a missing minority or an empty repo name"; exit 1; }
done
bad="$(malformed "$F")"
[ -z "$bad" ] || { echo "FAIL: scripts/drift-decisions lines are not '<id> <conform|declared|fine> <YYYY-MM-DD> <repo,repo,...|-> [note...]' with a real date; mavergreen-fleet drift refuses the whole file over one malformed line: $bad"; exit 1; }
echo "PASS: drift-decisions"
