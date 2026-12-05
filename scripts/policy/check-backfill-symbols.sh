#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-backfill-symbols-test.sh -- require complete archive readback and compare definitions within each architecture.
set -eu
LC_ALL=C; export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
if [ "$#" -ne 2 ]; then
  echo 'usage: check-backfill-symbols.sh MACPORTS_ARCHIVE FAMILY_ARCHIVE' >&2
  exit 2
fi
. "$SELF/lib/mach-nm.sh"
. "$SELF/lib/mach-interface.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/backfill-symbols.XXXXXX")
trap 'rm -rf "$w"' EXIT
definitions() {
  archive=$1
  case "$archive" in /*) ;; *) archive=$PWD/$archive ;; esac
  if [ ! -f "$archive" ] || ! shipyard_mach_interface "$archive" archive-symbols > "$w/interface"; then
    printf 'check-backfill-symbols: cannot measure Mach-O archive %s\n' "$archive" >&2
    return 2
  fi
  awk '$2=="export" {sub(/ export /," ");print}' "$w/interface" > "$2"
}
definitions "$1" "$w/macports"
definitions "$2" "$w/family"
comm -12 "$w/macports" "$w/family" > "$w/duplicates"
if [ -s "$w/duplicates" ]; then
  printf 'check-backfill-symbols: remove definitions already supplied by MacPorts\n' >&2
  cat "$w/duplicates" >&2
  exit 1
fi
