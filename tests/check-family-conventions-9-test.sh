#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib/conventions_fixture.sh"

gate() {  # $1 = dir
  (cd "$1" && sh "$S" 2>&1)
}
fails() {  # $1 = label, $2 = dir, $3 = phrase
  out="$(gate "$2")" && { echo "FAIL: $1 must fail"; exit 1; }
  printf '%s\n' "$out" | grep -q -- "$3" || { echo "FAIL: $1 should fail with '$3': $out"; exit 1; }
}
passes() {  # $1 = label, $2 = dir
  out="$(gate "$2")" || { echo "FAIL: $1 must pass: $out"; exit 1; }
}
add() { (cd "$1" && git add -A) >/dev/null 2>&1; }
case_dir() { d="$work/$1"; mkrepo "$d"; }

passes "baseline" "$work/ok"

# spec: SKILL.md "Family conventions" check 40 -- INGREDIENTS.md declares a versioning scheme.
case_dir nover
printf '# Build ingredients\n\n## Conformance deviations\n\n- packager:build/package.sh: fixtures build pkgs with the system packager\n' > "$d/INGREDIENTS.md"; add "$d"
fails "check 40: no ## Versioning" "$d" 'declares no versioning scheme'

case_dir calver
printf '# Build ingredients\n\n## Versioning\n\n- calver\n\n## Conformance deviations\n\n- packager:build/package.sh: fixtures build pkgs with the system packager\n' > "$d/INGREDIENTS.md"; add "$d"
fails "check 40: an unknown scheme" "$d" 'versioning entry .*calver'
fails "check 40: the fix names the grammar" "$d" 'fix the entry it names'

echo "PASS: check-family-conventions-9 (check 40)"
