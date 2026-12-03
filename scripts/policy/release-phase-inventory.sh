#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-release-phase-test.sh -- derive phase requests from the complete shared inventory; no product execution or partial conformance authority.
set -eu
umask 022
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;plan=;phase=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--plan)plan=$2;;--phase)phase=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
case "$phase" in before-sign|final);;*)exit 2;;esac
[ -d "$root" ] && [ -f "$plan" ] && [ ! -L "$plan" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
[ -f "$SELF/release-phase-inventory.awk" ] && [ ! -L "$SELF/release-phase-inventory.awk" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/release-phase-inventory.XXXXXX");pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
cp "$plan" "$w/plan"
sh "$SELF/release-inventory.sh" --root "$root" --plan "$w/plan" --out "$w/full" || exit 2
shasum -a 256 < "$w/full" > "$w/hash";read -r digest rest < "$w/hash"
SHIPYARD_RELEASE_PHASE=$phase SHIPYARD_COMPLETE_INVENTORY_SHA256=$digest awk -f "$SELF/release-phase-inventory.awk" "$w/full" > "$w/report" || exit 2
sh "$SELF/release-inventory.sh" --root "$root" --plan "$w/plan" --out "$w/rechecked" || exit 2
cmp -s "$w/full" "$w/rechecked" || { echo 'release-phase-inventory: complete source intent changed' >&2;exit 2; }
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
finished=1
