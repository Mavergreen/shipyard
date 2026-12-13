#!/bin/sh
# platform: host-agnostic
#   usage: install-action-bats-test.sh
#          install@v1's bats step warns when apt-get update fails and judges only the install: a
#          failed update with a good install passes, a failed install fails. Stubbed apt-get and id;
#          nothing is installed. Exit 0 clean, 1 on failure.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/install-action-bats.XXXXXX")"; trap 'rm -rf "$w"' EXIT
bad=0
fail() { echo "FAIL: install-action-bats: $*"; bad=1; }
python3 - "$root/.github/actions/install/action.yml" "$w/step" <<'PY' || exit 1
import sys, yaml
s = [s for s in yaml.safe_load(open(sys.argv[1]))["runs"]["steps"] if s.get("id") == "mav-bats"]
if len(s) != 1: print("FAIL: install-action-bats: expected one mav-bats step"); sys.exit(1)
open(sys.argv[2], "w").write(s[0]["run"])
PY
mkdir -p "$w/bin"
printf '#!/bin/sh\necho 0\n' > "$w/bin/id"
cat > "$w/bin/apt-get" <<'S'
#!/bin/sh
case "$1" in update) exit "${UPDATE_RC:-0}" ;; install) echo "$*" >> "$APT_LOG"; exit "${INSTALL_RC:-0}" ;; esac
S
chmod +x "$w/bin/id" "$w/bin/apt-get"
ln -s "$(command -v env)" "$w/bin/env"
_bash="$(command -v bash)"
step() { env -i PATH="$w/bin" APT_LOG="$w/log" UPDATE_RC="$1" INSTALL_RC="$2" "$_bash" "$w/step" > "$w/out" 2>&1; }
rc=0; step 100 0 || rc=$?
[ "$rc" = 0 ] || fail "a failed update with a good install must pass (exit $rc)"
grep -q '::warning::apt-get update failed (exit 100)' "$w/out" || fail "a failed update must warn: $(cat "$w/out")"
grep -q 'bats: installed via apt' "$w/out" || fail "the install must still run"
grep -q 'install -y -qq bats' "$w/log" || fail "apt-get install bats was not called"
rc=0; step 0 100 || rc=$?
[ "$rc" != 0 ] || fail "a failed install must fail the step"
rc=0; step 0 0 || rc=$?
[ "$rc" = 0 ] && ! grep -q '::warning::' "$w/out" || fail "a clean update and install must pass without a warning"
[ "$bad" -eq 0 ] || exit 1
echo "PASS: install-action-bats"
