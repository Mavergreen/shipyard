#!/bin/sh
# platform: host-agnostic
# spec: tests/test-plan-exemptions-test.sh -- exception scope binds all source facts without referring to its own record.
set -eu
[ $# = 1 ] && [ -r "$1" ] || exit 2
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/test-context.XXXXXX")";finished=0
trap 'rc=$?; rm -rf "$w"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
sh "$SELF/format.sh" validate "$1" || exit 2
awk -F '\t' '$1=="subject" && $2!="test-exemptions.tsv" {print}' "$1" > "$w/subjects" || exit 2
[ -s "$w/subjects" ] || exit 2
printf 'schema\tshipyard-test-context/v1\n' > "$w/context"
LC_ALL=C sort "$w/subjects" >> "$w/context" || exit 2
shasum -a 256 < "$w/context" > "$w/hash" || exit 2
read -r digest rest < "$w/hash" || exit 2
[ "${#digest}" = 64 ] || exit 2
printf '%s\n' "$digest"
finished=1
