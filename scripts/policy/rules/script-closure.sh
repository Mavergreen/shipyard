#!/bin/sh
# platform: host-agnostic
# spec: tests/script-closure.bats -- verify actual copied dependencies with the shared transitive list and refuse symlink substitutes.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)
[ "$#" -ge 2 ] && [ -d "$1" ] && [ ! -L "$1" ] || exit 2
copied=$(CDPATH='' cd "$1" && pwd -P) || exit 2
shift
w=$(mktemp -d "${TMPDIR:-/tmp}/script-copy-closure.XXXXXX") || exit 2
trap 'rm -rf "$w"' EXIT
sh "$SELF/script-closure.sh" "$@" > "$w/list" || exit 2
[ -s "$w/list" ] || exit 2
status=0
mismatch() {
  printf 'script-closure: %s: %s\n' "$1" "$2" >&2
  status=1
}
mode() {
  if observed_mode=$(stat -f '%Lp' "$1" 2>/dev/null);then
    printf '%s\n' "$observed_mode"
  else
    stat -c '%a' "$1"
  fi
}
while IFS= read -r dependency;do
  case "$dependency" in ''|/*|.|..|../*|*/../*|*/..|*/./*|./*|*//*)exit 2;;esac
  current=$copied/$dependency
  if [ ! -f "$current" ] || [ -L "$current" ];then
    mismatch "$dependency" 'missing or not a regular copied file'
    continue
  fi
  parent=$current
  while [ "$parent" != "$copied" ];do
    parent=${parent%/*}
    if [ -L "$parent" ];then break;fi
  done
  if [ "$parent" != "$copied" ];then
    mismatch "$dependency" 'copied path traverses a symbolic link'
    continue
  fi
  rc=0;cmp -s "$SELF/$dependency" "$current" || rc=$?
  case "$rc" in
    0);;
    1)mismatch "$dependency" 'copied bytes differ from the shared file';continue;;
    *)exit 2;;
  esac
  source_mode=$(mode "$SELF/$dependency") || exit 2
  copied_mode=$(mode "$current") || exit 2
  [ "$source_mode" = "$copied_mode" ] || mismatch "$dependency" 'copied mode differs from the shared file'
done < "$w/list"
exit "$status"
