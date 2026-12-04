#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh -- later tiers retain checkout obligations and never collect credentials while their local prerequisites fail.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/tier-composition.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir "$w/host-bin"
FLEET_TIER_MARKER=$w/entered;export FLEET_TIER_MARKER
printf '#!/bin/sh\nprintf entered > "$FLEET_TIER_MARKER"\nexit 95\n' > "$w/host-bin/mavergreen-fleet"
chmod 755 "$w/host-bin/mavergreen-fleet"
git -C "$r" -c core.hooksPath=/dev/null -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm fixture
sh "$scripts/policy-check.sh" --root "$r" --format records > "$w/baseline"
printf '1.0\n' > "$r/VERSION";git -C "$r" add -f VERSION
rc=0
PATH="$w/host-bin:$PATH" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo Mavergreen/demo --format records > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: remote mode forgot checkout violation: $rc expected 1";cat "$w/out" "$w/error";exit 1; }
[ ! -e "$FLEET_TIER_MARKER" ] || { echo 'FAIL: credential provider entered before checkout passed';exit 1; }
awk -F '\t' '$1=="result" && $2=="version-untracked" && $3=="fail" {ok=1} END{exit !ok}' "$w/out"
git -C "$r" rm -q --cached VERSION;rm "$r/VERSION"
mkdir "$r/component";printf 'component\n' > "$r/component/INGREDIENTS.md";git -C "$r" add component
rc=0
PATH="$w/host-bin:$PATH" sh "$scripts/policy-check.sh" --root "$r/component" --repo-state --repo Mavergreen/demo --format records > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$FLEET_TIER_MARKER" ] || { echo "FAIL: incomplete repository root returned $rc expected 2";exit 1; }
mkdir -p "$r/.github/workflows";printf 'jobs: [\n' > "$r/.github/workflows/ci.yml"
git -C "$r" add .github
rc=0
PATH="$w/host-bin:$PATH" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo Mavergreen/demo --format records > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$FLEET_TIER_MARKER" ] || { echo 'FAIL: blocked checkout reached credential provider';exit 1; }
printf 'PASS: policy-tier-composition\n'
