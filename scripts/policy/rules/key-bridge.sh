#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-key-bridge-source-test.sh -- the public checkout gate consumes the authored signing reason view.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = key-bridge ] || exit 2
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind);;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-key-bridge.XXXXXX");trap 'rm -rf "$w"' EXIT
status=0
sh "$SELF/workflow/script-location.sh" --contract key-bridge --root "$root" --snapshot "$snapshot" --out "$w/report" || status=$?
[ "$status" -le 2 ] && [ -s "$w/report" ] || exit 2
cat "$w/report"
