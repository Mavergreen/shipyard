#!/bin/sh
# platform: host-agnostic
# usage: sh tests/pin-config-h-test.sh
#        scripts/pin_config_h.sh: a #define and an #undef are each pinned either way, with a value holding
#        sed's metacharacters; a macro configure did not write fails the call and leaves config.h unchanged,
#        as does a bad name or a newline; a prefix of another macro's name is not touched.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
P="$here/../scripts/pin_config_h.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/pin-config-h.XXXXXX")"
trap 'rm -rf "$w"' EXIT
fail=0
bad() { echo "FAIL: $*"; fail=1; }
cat > "$w/config.h" <<'H'
/* config.h.  Generated from config.h.in by configure.  */
#define HAVE_DEV_PTMX 1
#define HAVE_DEV_PTMX_EXTRA 1
/* #undef BROKEN_ONE_BYTE_DIRENT_D_NAME */
#define HAVE_PROC_PID 1
#define HAVE_FLAG
/* #undef WANT_PATH */
H
cp "$w/config.h" "$w/orig.h"

echo "== pin both ways"
sh "$P" "$w/config.h" HAVE_DEV_PTMX=undef BROKEN_ONE_BYTE_DIRENT_D_NAME=1 HAVE_PROC_PID=undef HAVE_FLAG=undef \
  'WANT_PATH="/a|b&c\d"' || bad "pinning exited $?"
cat > "$w/want.h" <<'H'
/* config.h.  Generated from config.h.in by configure.  */
/* #undef HAVE_DEV_PTMX */
#define HAVE_DEV_PTMX_EXTRA 1
#define BROKEN_ONE_BYTE_DIRENT_D_NAME 1
/* #undef HAVE_PROC_PID */
/* #undef HAVE_FLAG */
#define WANT_PATH "/a|b&c\d"
H
cmp -s "$w/config.h" "$w/want.h" || bad "pinned config.h differs: $(diff "$w/want.h" "$w/config.h" | tr '\n' '|')"
sh "$P" "$w/config.h" HAVE_DEV_PTMX=undef || bad "pinning an already-pinned macro again exited $?"
cmp -s "$w/config.h" "$w/want.h" || bad "pinning again changed config.h"

echo "== refusals leave config.h as it was"
for c in "1|NO_SUCH=1|has no NO_SUCH" "1|HAVE_DEV_PTM=1|has no HAVE_DEV_PTM" "2|1BAD=1|not a C identifier" \
         "2|BAD-NAME=1|not a C identifier" "2|HAVE_DEV_PTMX|not MACRO=VALUE"; do
  rc_want=${c%%|*}; rest=${c#*|}; arg=${rest%%|*}; want=${rest#*|}
  cp "$w/orig.h" "$w/r.h"
  rc=0; sh "$P" "$w/r.h" HAVE_PROC_PID=undef "$arg" 2> "$w/err" || rc=$?
  [ "$rc" = "$rc_want" ] || bad "$arg exited $rc, not $rc_want"
  grep -qF "$want" "$w/err" || bad "$arg: the refusal does not say '$want': $(cat "$w/err")"
  cmp -s "$w/r.h" "$w/orig.h" || bad "$arg: a refused call changed config.h"
done
cp "$w/orig.h" "$w/r.h"
rc=0; sh "$P" "$w/r.h" "HAVE_FLAG=a
b" 2>/dev/null || rc=$?
[ "$rc" = 2 ] && cmp -s "$w/r.h" "$w/orig.h" || bad "a newline in a value exited $rc or changed config.h"
rc=0; sh "$P" "$w/none.h" HAVE_FLAG=1 2>/dev/null || rc=$?
[ "$rc" = 1 ] || bad "a missing config.h exited $rc, not 1"
[ -z "$(find "$w" -name '*.pin.*')" ] || bad "a temporary file was left behind"

[ "$fail" -eq 0 ] || exit 1
echo "pin-config-h-test: OK"
