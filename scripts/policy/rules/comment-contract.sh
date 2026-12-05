#!/bin/sh
# platform: host-agnostic
# spec: tests/check-comments-test.sh -- decision registry IDs select the same linter used by family check 15.
set -eu
[ "$#" -ge 3 ] && [ "$2" = --root ] && [ -d "$3" ] || exit 2
id=$1;root=$3;shift 3
case "$id" in comment-reason|comment-citation|comment-exceptions|comments-minimal);;*)exit 2;;esac
SELF=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)
cd "$root"
exec sh "$SELF/check-comments.sh" --contract "$id" "$@"
