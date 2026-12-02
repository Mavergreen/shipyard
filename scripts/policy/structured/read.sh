#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-json-reader-test.sh -- publish only a complete strict structured model, never a valid prefix of malformed output.
set -eu
[ $# = 4 ] && [ "$1" = read-json ] && [ "$3" = --out ] && [ -f "$2" ] && [ -r "$2" ] && [ ! -e "$4" ] && [ ! -L "$4" ] || exit 2
INPUT=$2; OUT=$4
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/structured-read.XXXXXX")"; pending=;finished=0
trap 'rc=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
LC_ALL=C tr -d '\000' < "$INPUT" > "$w/input" || exit 2
cmp -s "$INPUT" "$w/input" || exit 2
LC_ALL=C awk -v source="$INPUT" -f "$SELF/json-library.awk" -f "$SELF/json.awk" "$w/input" > "$w/nodes" || exit 2
[ -s "$w/nodes" ] || exit 2
printf 'schema\tshipyard-structured/v1\n' > "$w/model"
printf 'identity\tsource-file\t' >> "$w/model"
printf '%s' "$INPUT" | sh "$SELF/../format.sh" encode >> "$w/model" || exit 2
printf '\n' >> "$w/model"
shasum -a 256 < "$w/input" > "$w/hash" || exit 2
read -r digest rest < "$w/hash" || exit 2
[ "${#digest}" = 64 ] || exit 2
printf 'identity\tsource-sha256\t%s\nidentity\tformat\tjson\n' "$digest" >> "$w/model"
cat "$w/nodes" >> "$w/model" || exit 2
printf 'end\t%s\n' "$(awk 'END {print NR-1}' "$w/model")" >> "$w/model"
pending="$(mktemp "$OUT.pending.XXXXXX")" || exit 2
cp "$w/model" "$pending" || exit 2
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || exit 2
mv "$pending" "$OUT" || exit 2
pending=;finished=1
