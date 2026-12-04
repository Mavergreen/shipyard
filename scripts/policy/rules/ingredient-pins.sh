#!/bin/sh
# platform: host-agnostic
# spec: tests/ingredient-pins-test.sh -- measure the same workflow selectors GitHub evaluates.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
own_only=0
if [ "${1:-}" = --own-upstream ];then own_only=1;shift;fi
[ "$#" -le 1 ] || exit 2
caller="${1:-.github/workflows/repackage-on-ingredient-bump.yml}"
if [ ! -e "$caller" ] && [ ! -L "$caller" ];then exit 0;fi
[ -f "$caller" ] && [ ! -L "$caller" ] || { echo 'ingredient-pins: workflow must be a regular file' >&2;exit 2; }
w=$(mktemp -d "${TMPDIR:-/tmp}/ingredient-pins.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$SELF/workflow/model.sh" read "$caller" --out "$w/model" || exit 2
: > "$w/files"
if [ "$own_only" = 0 ];then
 if [ "$(pwd -P)" = "${SHIPYARD_VERSION_METADATA_ROOT:-}" ];then
  git -C "$SHIPYARD_VERSION_METADATA_ROOT" ls-files > "$w/files" || exit 2
 else
  sh "$SELF/git-read.sh" . ls-files > "$w/files" || { echo 'ingredient-pins: cannot enumerate tracked paths' >&2;exit 2; }
 fi
fi
LC_ALL=C awk -v model="$w/model" -v own_only="$own_only" -f "$SELF/workflow/filter-pattern.awk" -f "$SELF/workflow/ingredient-upstream.awk" -f "$SELF/workflow/ingredient-pins.awk" "$w/model" "$w/files"
