#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-family-conventions.sh -- the gate is the pinned mavergreen-fleet check: its
#       findings fail the gate, a clean check passes it, a repo with no release.yml is not judged,
#       and a fleet that cannot be had fails the gate rather than skipping it.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/check-family-conventions.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/family-conventions.XXXXXX")"; trap 'rm -rf "$work"' EXIT  # template: 10.9 BSD mktemp requires one
mkdir -p "$work/ok/.github/workflows"; printf 'name: release\n' > "$work/ok/.github/workflows/release.yml"
V="$(tr -d ' \t\n' < "$here/../components/fleet/version")"
fails=0
SY="$(cd "$here/../scripts" && pwd)"; GF="$SY/conventions-grandfathered"; export SY GF
gate() { rc=0; out="$(cd "$1" && sh "$S" 2>&1)" || rc=$?; }

mkdir -p "$work/bin"
printf '#!/bin/sh\n[ "$1" = --version ] && { echo "mavergreen-fleet %s"; exit 0; }\n[ "$*" = "check --shipyard $SY --grandfathered $GF ." ] || { echo "stub fleet: called as $*, want check --shipyard $SY --grandfathered $GF ." >&2; exit 2; }\necho ".github/workflows/release.yml:3: only-shared-publisher: a planted finding"\nexit 1\n' "$V" > "$work/bin/finds"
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
mkdir -p "$work/notproduct"
MAVERGREEN_FLEET="$work/bin/finds"
gate "$work/notproduct"
[ "$rc" -eq 0 ] || { echo "FAIL a repo with no release.yml is not judged: exit $rc"; printf '%s\n' "$out" | sed 's/^/    | /'; fails=$((fails + 1)); }

MAVERGREEN_FLEET="$work/bin/absent"
gate "$work/ok"
if [ "$rc" -eq 0 ] || ! printf '%s\n' "$out" | grep -q 'mavergreen-fleet'; then
  echo "FAIL a fleet that cannot be had must fail the gate, naming fleet: exit $rc"; fails=$((fails + 1))
fi

[ "$fails" -eq 0 ] || exit 1
echo "PASS: check-family-conventions-fleet"
