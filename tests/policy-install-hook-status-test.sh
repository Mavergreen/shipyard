#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/install-hook-status.sh -- validate the authored hook status boundaries without running any hook.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/policy-install-hook-status.XXXXXX"); trap 'rm -rf "$work"' EXIT
check=$here/scripts/policy/install-hook-status.sh
run() {
  expected=$1; path=$2; rc=0
  sh "$check" "$path" > "$work/out" 2> "$work/error" || rc=$?
  if [ "$rc" != "$expected" ]; then
    cat "$work/out" "$work/error"
    printf 'FAIL: hook status check returned %s, expected %s\n' "$rc" "$expected"
    exit 1
  fi
}
cat > "$work/pass.sh" <<'HOOK'
# exit and set -e would disrupt the Installer verdict.
_rc=0
case "$ROOT" in
  exit) printf '%s\n' 'set -e is not a status check' ;;
esac
set -- -e
set +e
if [ -z "$ROOT" ]; then
  printf '%s\n' ready || _rc=1
fi
[ "$_rc" -eq 0 ]
HOOK
run 0 "$work/pass.sh"
cat > "$work/fail.sh" <<'HOOK'
set -eu
set -o errexit
false || command exit 1
set '-e'
HOOK
run 1 "$work/fail.sh"
grep -qF ':1: errexit' "$work/error"
grep -qF ':2: errexit' "$work/error"
grep -qF ':3: exit' "$work/error"
grep -qF ':4: errexit' "$work/error"
cat > "$work/tail.sh" <<'HOOK'
printf '%s\n' ready
[ -z "$ROOT" ] &&
  printf '%s\n' "booted"
HOOK
run 1 "$work/tail.sh"
grep -qF ':2: terminal ROOT guard' "$work/error"
printf '%s\n' '[ -z "${ROOT}" ] && : || :' > "$work/handled.sh"
run 0 "$work/handled.sh"
printf '%s\n' 'if then' > "$work/invalid.sh"
run 1 "$work/invalid.sh"
run 2 "$work/absent.sh"
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
stage="$work/stage"
product="$stage/usr/local/mavergreen/openssh"
mkdir -p "$product"
printf '%s\n' payload > "$product/content"
stage_hook() {
  scripts_out=$1
  shift
  sh "$scripts/stage_product.sh" --stage "$stage" --product openssh --name OpenSSH \
    --version 1 --scripts-out "$scripts_out" "$@"
}
rc=0
stage_hook "$work/refused" --strict-hooks --preinstall-hook "$work/fail.sh" \
  > "$work/stage-out" 2> "$work/stage-error" || rc=$?
[ "$rc" = 1 ] && [ ! -e "$work/refused" ] && [ ! -e "$product/mavergreen.plist" ] ||
  { cat "$work/stage-error"; exit 1; }
grep -qF "preinstall:3: exit" "$work/stage-error"
grep -qF "$work/fail.sh did not pass strict status checks" "$work/stage-error"
stage_hook "$work/strict" --strict-hooks --postinstall-hook "$work/pass.sh"
grep -qF '_rc=0' "$work/strict/postinstall"
stage_hook "$work/legacy" --preinstall-hook "$work/fail.sh"
grep -qF 'false || command exit 1' "$work/legacy/preinstall"
printf 'PASS: policy-install-hook-status\n'
