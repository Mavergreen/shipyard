#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-family-conventions.sh -- the gate runs the pinned mavergreen-fleet check
#       first; its findings fail the gate, a clean check leaves the shell checks
#       running, and a fleet that cannot be had fails the gate rather than skipping it.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib/conventions_fixture.sh"
V="$(tr -d ' \t\n' < "$here/../components/fleet/version")"
fails=0
# spec: scripts/conventions-grandfathered -- fleet's checks 36 and 38 read the same grandfathered lines the shell checks did.
GF="$(cd "$here/../scripts" && pwd)/conventions-grandfathered"; export GF
gate() { rc=0; out="$(cd "$1" && sh "$S" 2>&1)" || rc=$?; }

mkdir -p "$work/bin"
printf '#!/bin/sh\n[ "$1" = --version ] && { echo "mavergreen-fleet %s"; exit 0; }\n[ "$*" = "check --grandfathered $GF ." ] || { echo "stub fleet: called as $*, want check --grandfathered $GF ." >&2; exit 2; }\necho ".github/workflows/release.yml:3: only-shared-publisher: a planted finding"\nexit 1\n' "$V" > "$work/bin/finds"
chmod +x "$work/bin/finds"
MAVERGREEN_FLEET="$work/bin/finds"; export MAVERGREEN_FLEET
gate "$work/ok"
if [ "$rc" -ne 1 ] || ! printf '%s\n' "$out" | grep -q 'release.yml:3: only-shared-publisher: a planted finding'; then
  echo "FAIL a fleet finding must fail the gate and print the finding: exit $rc"; printf '%s\n' "$out" | sed 's/^/    | /'; fails=$((fails + 1))
fi

printf '#!/bin/sh\n[ "$1" = --version ] && { echo "mavergreen-fleet %s"; exit 0; }\nexit 0\n' "$V" > "$work/bin/clean"
chmod +x "$work/bin/clean"
MAVERGREEN_FLEET="$work/bin/clean"
gate "$work/ok"
[ "$rc" -eq 0 ] || { echo "FAIL a clean fleet on a compliant repo must pass: exit $rc"; printf '%s\n' "$out" | sed 's/^/    | /'; fails=$((fails + 1)); }
mkrepo "$work/c"; printf '# Build ingredients\n\n## Conformance deviations\n\n- packager:build/package.sh: fixtures build pkgs with the system packager\n' > "$work/c/INGREDIENTS.md"
(cd "$work/c" && git add -A) >/dev/null 2>&1 || exit 1
gate "$work/c"
if [ "$rc" -eq 0 ] || ! printf '%s\n' "$out" | grep -q 'declares no versioning scheme'; then
  echo "FAIL after a clean fleet the shell checks still run: no ## Versioning must fail, exit $rc"; fails=$((fails + 1))
fi

MAVERGREEN_FLEET="$work/bin/absent"
gate "$work/ok"
if [ "$rc" -eq 0 ] || ! printf '%s\n' "$out" | grep -q 'mavergreen-fleet'; then
  echo "FAIL a fleet that cannot be had must fail the gate, naming fleet: exit $rc"; fails=$((fails + 1))
fi

[ "$fails" -eq 0 ] || exit 1
echo "PASS: check-family-conventions-fleet"
