#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-check-test.sh -- authored-source checks block when declared vendor ownership needs an unimplemented proof adapter.
set -eu
[ $# = 2 ] && [ -d "$1" ] && [ -r "$2" ] || exit 2
ROOT=$1; SNAPSHOT=$2; w=; finished=0
trap 'st=$?; [ -z "$w" ] || rm -rf "$w"; if [ "$st" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi' EXIT
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
expected="$(awk -F '\t' '$1=="subject" && $2=="INGREDIENTS.md" && $3=="file" {print $5}' "$SNAPSHOT")"
if [ ! -e "$ROOT/INGREDIENTS.md" ] && [ ! -L "$ROOT/INGREDIENTS.md" ]; then
  [ -z "$expected" ] || exit 2
  finished=1; exit 0
fi
[ ! -L "$ROOT/INGREDIENTS.md" ] && [ -f "$ROOT/INGREDIENTS.md" ] && [ -n "$expected" ] || exit 2
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-source-scope.XXXXXX")"
mkdir "$w/root"
cp "$ROOT/INGREDIENTS.md" "$w/root/INGREDIENTS.md" || exit 2
shasum -a 256 "$w/root/INGREDIENTS.md" > "$w/hash" || exit 2
read -r actual remainder < "$w/hash" || exit 2
[ "$expected" = "$actual" ] || { echo 'source-scope: ingredient declarations changed after snapshot' >&2; exit 2; }
sh "$SELF/../lib/vendored.sh" --list "$w/root" > "$w/vendors" || exit 2
[ ! -s "$w/vendors" ] || { echo 'source-scope: declared vendored source needs the pending verified ownership adapter; existing gates remain required' >&2; exit 2; }
finished=1
