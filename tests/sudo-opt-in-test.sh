#!/bin/sh
# platform: host-agnostic
#   usage: sudo-opt-in-test.sh
#          scripts/lib/sudo-opt-in.sh: sudo -n is asked for under CI, or by MAVERGREEN_ALLOW_SUDO=1, and
#          never tried otherwise (GUEST_ALLOW_SUDO, its first name, is gone); a recording sudo proves it. Exit 0 clean, 1 on failure.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/sudo-opt-in.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fails=0
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }
mkdir "$w/bin"
printf '#!/bin/sh\necho "$*" >> "%s/calls"\n' "$w" > "$w/bin/sudo"; chmod +x "$w/bin/sudo"
check() {  # $1 = case, $2 = expected exit of the probe, $3 = whether sudo must have run (yes/no); the rest = env
  _c="$1" _e="$2" _r="$3"; shift 3; rm -f "$w/calls"; rc=0
  env -u CI -u MAVERGREEN_ALLOW_SUDO -u SUDO PATH="$w/bin:$PATH" "$@" \
    sh -c '. "$1"; shipyard_sudo_n' sh "$here/../scripts/lib/sudo-opt-in.sh" || rc=$?
  [ "$rc" -eq "$_e" ] || fail "$_c: shipyard_sudo_n exited $rc, want $_e"
  if [ "$_r" = yes ]; then [ "$(cat "$w/calls" 2> /dev/null)" = "-n true" ] || fail "$_c: sudo -n true was not tried"
  else [ ! -e "$w/calls" ] || fail "$_c: sudo ran unasked: $(cat "$w/calls")"; fi
}
check "unasked" 1 no
check "unasked, CI empty" 1 no CI=
check "MAVERGREEN_ALLOW_SUDO other than 1" 1 no MAVERGREEN_ALLOW_SUDO=yes
check "under CI" 0 yes CI=true
check "asked" 0 yes MAVERGREEN_ALLOW_SUDO=1
check "guest.sh's first name, gone" 1 no GUEST_ALLOW_SUDO=1
rc=0; env -u CI -u MAVERGREEN_ALLOW_SUDO SUDO= sh -c '. "$1"; shipyard_sudo_unasked' sh "$here/../scripts/lib/sudo-opt-in.sh" || rc=$?
[ "$rc" -ne 0 ] || fail "a caller's SUDO= is its own choice, not an unasked sudo"
rc=0; env -u CI -u MAVERGREEN_ALLOW_SUDO -u SUDO sh -c '. "$1"; shipyard_sudo_unasked' sh "$here/../scripts/lib/sudo-opt-in.sh" || rc=$?
[ "$rc" -eq 0 ] || fail "with no SUDO, no CI and no opt-in, sudo is unasked"
# spec: https://docs.github.com/en/actions/reference/workflows-and-actions/variables -- every GitHub runner sets
#       CI=true (and GITHUB_ACTIONS=true), so on one, the environment as the job hands it over asks for sudo -n
if [ "${GITHUB_ACTIONS:-}" = true ]; then
  _f=$fails
  [ "${CI:-}" = true ] || fail "this GitHub runner left CI unset ('${CI:-}'), so the opt-in library would treat it as outside CI"
  rc=0; sh -c '. "$1"; shipyard_sudo_asked' sh "$here/../scripts/lib/sudo-opt-in.sh" || rc=$?
  [ "$rc" -eq 0 ] || fail "on this GitHub runner, as the job hands it over, sudo -n must be asked for"
  [ "$fails" -ne "$_f" ] || echo "ok: on this GitHub runner (CI=${CI:-}) the opt-in library asks for sudo -n, as before"
fi
[ "$fails" -eq 0 ] || { echo "FAIL: $fails case(s) in sudo-opt-in"; exit 1; }
echo "PASS: sudo-opt-in"
