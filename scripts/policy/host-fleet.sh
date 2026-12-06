#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-fleet-boundary-test.sh -- resolve only host Fleet outside the candidate root.
set -eu
[ "$#" -eq 1 ] || exit 2
root=$1
unavailable() { printf '%s\n' "$1" >&2; exit 2; }
fleet=$(command -v mavergreen-fleet) || unavailable 'install host mavergreen-fleet for read-only repository state checks'
case "$fleet" in /*);;*)unavailable 'Fleet must be an external absolute host executable';;esac
cursor=$fleet;links=0
while [ -L "$cursor" ];do
 links=$((links+1));[ "$links" -le 40 ] || unavailable 'Fleet symlink loop'
 target=$(readlink "$cursor") || unavailable 'cannot resolve Fleet'
 case "$target" in /*)cursor=$target;;*)cursor=$(dirname "$cursor")/$target;;esac
done
parent=$(CDPATH='' cd "$(dirname "$cursor")" && pwd -P) || unavailable 'cannot resolve Fleet parent'
fleet=$parent/$(basename "$cursor")
case "$fleet" in "$root"/*)unavailable 'candidate-owned Fleet cannot receive credentials';;esac
[ -f "$fleet" ] && [ -x "$fleet" ] || unavailable 'Fleet executable is unavailable'
printf '%s\n' "$fleet"
