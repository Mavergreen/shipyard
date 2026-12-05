#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh scripts/policy/fleet-bridge.sh -- candidate tools and temporary directories never host credential-bearing Fleet discovery.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
scripts=$(CDPATH='' cd "$scripts" && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/fleet-boundary.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$(CDPATH='' cd "$w/product" && pwd -P)
mkdir -p "$r/bin" "$w/host"
for tool in awk basename cat chmod cmp comm cp cut date dirname env find git grep head ln ls mkdir mktemp mv od readlink rm rmdir sed sh shasum sort stat tail tr uniq wc xargs;do
 path=$(command -v "$tool") || exit 2
 case "$path" in /*)ln -s "$path" "$w/host/$tool";;*)exit 2;;esac
done
FLEET_BOUNDARY_MARKER=$w/candidate-executed;export FLEET_BOUNDARY_MARKER
cat > "$r/bin/awk" <<'BAD'
#!/bin/sh
printf 'candidate awk ran\n' > "$FLEET_BOUNDARY_MARKER"
exit 93
BAD
cat > "$r/bin/mavergreen-fleet" <<'BAD'
#!/bin/sh
printf 'candidate Fleet ran\n' > "$FLEET_BOUNDARY_MARKER"
exit 94
BAD
chmod 755 "$r/bin/awk" "$r/bin/mavergreen-fleet"
rc=0
PATH="$r/bin:$w/host" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo Mavergreen/demo --format records > "$w/out" 2> "$w/error" || rc=$?
[ ! -e "$FLEET_BOUNDARY_MARKER" ] || { echo 'FAIL: candidate tool executed before safe Fleet discovery';cat "$FLEET_BOUNDARY_MARKER";exit 1; }
[ "$rc" = 2 ] && grep -q 'mavergreen-fleet' "$w/error" || { echo "FAIL: missing host Fleet returned $rc without named remedy";cat "$w/error";exit 1; }
ln -s "$r/bin/mavergreen-fleet" "$w/host/mavergreen-fleet"
rc=0
PATH="$w/host" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo Mavergreen/demo --format records > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$FLEET_BOUNDARY_MARKER" ] || { echo 'FAIL: external alias ran a candidate-owned Fleet';exit 1; }
rm "$w/host/mavergreen-fleet"
cat > "$w/host/mavergreen-fleet" <<'FLEET'
#!/bin/sh
printf 'host Fleet was entered\n' > "$FLEET_BOUNDARY_MARKER"
printf '{}\n'
exit 1
FLEET
chmod 755 "$w/host/mavergreen-fleet"
mkdir -p "$r/ignored-work/tmp" "$r/.github/workflows"
printf 'on:\n  push:\n    branches: [main]\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo test\n' > "$r/.github/workflows/ci.yml"
git -C "$r" add .
git -C "$r" -c core.hooksPath=/dev/null -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm fixture
rc=0
PATH="$w/host" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo Mavergreen/demo --format records > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ -f "$FLEET_BOUNDARY_MARKER" ] || { echo 'FAIL: host Fleet control did not reach the provider';cat "$w/error";exit 1; }
rm "$FLEET_BOUNDARY_MARKER"
identity_bad=0
rc=0
PATH="$w/host" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo Mavergreen/.github --format records > "$w/out" 2> "$w/error" || rc=$?
if [ "$rc" != 2 ] || [ ! -e "$FLEET_BOUNDARY_MARKER" ];then echo 'FAIL: legitimate profile repository did not reach the host provider';identity_bad=1;fi
rm -f "$FLEET_BOUNDARY_MARKER"
invalid_repo=$(printf '%s\n%s' Mavergreen/demo credential-canary)
rc=0
PATH="$w/host" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo "$invalid_repo" --format records > "$w/out" 2> "$w/error" || rc=$?
if [ "$rc" != 2 ] || [ -e "$FLEET_BOUNDARY_MARKER" ];then echo 'FAIL: multi-line repository reached the credential provider';identity_bad=1;fi
if grep -q credential-canary "$w/out" "$w/error";then echo 'FAIL: invalid repository contents disclosed';identity_bad=1;fi
[ "$identity_bad" = 0 ] || exit 1
ln -s "$r/ignored-work/tmp" "$w/temporary-alias"
for temporary in "$r/ignored-work/tmp" "$w/temporary-alias";do
 rc=0
 TMPDIR="$temporary" PATH="$w/host" sh "$scripts/policy-check.sh" --root "$r" --repo-state --repo Mavergreen/demo --format records > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$FLEET_BOUNDARY_MARKER" ] || { echo 'FAIL: Fleet ran in candidate-owned temporary storage';exit 1; }
 grep -q 'temporary workspace is candidate-owned' "$w/error" || { echo 'FAIL: candidate temporary workspace lacked its explicit ownership diagnosis';cat "$w/error";exit 1; }
done
rm "$w/host/mavergreen-fleet"
prefix=$w/prefix
mkdir -p "$prefix/bin" "$prefix/share/cmake/MavericksShipyard"
cp -pR "$scripts" "$prefix/share/cmake/MavericksShipyard/scripts"
cp -p "$scripts/shipyard-check-launcher.sh" "$prefix/bin/shipyard-check"
chmod 755 "$prefix/bin/shipyard-check"
ln -s "$prefix/bin/shipyard-check" "$w/shipyard-check"
for tool in readlink dirname sh;do cp -p "$r/bin/awk" "$r/bin/$tool";done
rc=0
PATH="$r/bin:$w/host" /bin/sh "$w/shipyard-check" --root "$r" --repo-state --repo Mavergreen/demo --format records > "$w/out" 2> "$w/error" || rc=$?
[ ! -e "$FLEET_BOUNDARY_MARKER" ] || { echo 'FAIL: installed launcher ran a candidate tool before policy dispatch';exit 1; }
[ "$rc" = 2 ] && grep -q 'mavergreen-fleet' "$w/error" || { echo 'FAIL: installed launcher did not reach safe Fleet discovery';cat "$w/error";exit 1; }
printf 'PASS: policy-fleet-boundary\n'
