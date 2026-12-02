#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-bindings-test.sh and tests/policy-workflow-syntax-test.sh -- copied metadata must be an unchanged regular source subject, not an executable hook or inferred declaration.
set -eu
allow_candidate=0
case "$#:${5:-}" in 4:) ;;5:--allow-candidate)allow_candidate=1;;*)exit 2;;esac
[ -d "$1" ] && [ -f "$2" ] && [ ! -e "$4" ] && [ ! -L "$4" ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
root=$1;snapshot=$2;encoded=$3;out=$4
sh "$SELF/format.sh" validate "$snapshot" || exit 2
path=$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode) || exit 2
case "$path" in ''|/*|.|..|../*|*/../*|*/..|*/./*|./*|*//*)exit 2;;esac
expected=$(awk -F '\t' -v path="$encoded" -v candidate="$allow_candidate" '$1=="subject" && $2==path && $3=="file" && ($7=="tracked" || (candidate && $7=="candidate")) {print $5}' "$snapshot")
[ "${#expected}" = 64 ] && [ -f "$root/$path" ] && [ ! -L "$root/$path" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/frozen-input.XXXXXX");trap 'rm -rf "$w"' EXIT
cp "$root/$path" "$w/input"
shasum -a 256 < "$w/input" > "$w/hash";read -r actual rest < "$w/hash"
[ "$actual" = "$expected" ] || exit 2
cp "$w/input" "$out"
