#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-reader-test.sh -- publish only a complete source-bound native workflow model.
set -eu
LC_ALL=C; export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
[ "${1:-}" != darwin-guest ] || { shift;exec sh "$SELF/darwin-guest.sh" "$@"; }
case "${1:-}" in concurrency|matrix|capabilities|applicable|evaluate|closure|validate-closure|permissions|call-inputs|graph|producer|notes-transfer|upstream-dispatch|pin-bot-token|test-discovery|toolchain-pins|build-step-parity) command=$1;shift;exec sh "$SELF/$command.sh" "$@";;esac
[ $# -ge 4 ] && [ "$1" = read ] || exit 2
INPUT=$2;shift 2
OUT=;revision=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --out)OUT=$2;;--revision)revision=$2;;*)exit 2;;esac
 shift 2
done
[ -n "$OUT" ] && [ -f "$INPUT" ] && [ -r "$INPUT" ] && [ ! -e "$OUT" ] && [ ! -L "$OUT" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-model.XXXXXX");pending=;finished=0
trap 'rc=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
LC_ALL=C tr -d '\000' < "$INPUT" > "$w/input" || exit 2
cmp -s "$INPUT" "$w/input" || exit 2
LC_ALL=C awk -v source="$INPUT" -f "$SELF/read.awk" "$w/input" > "$w/nodes" || exit 2
[ -s "$w/nodes" ] || exit 2
printf 'schema\tshipyard-structured/v1\nidentity\tsource-file\t' > "$w/model"
printf '%s' "$INPUT" | sh "$SELF/../format.sh" encode >> "$w/model" || exit 2
printf '\n' >> "$w/model"
shasum -a 256 < "$w/input" > "$w/hash" || exit 2
read -r digest rest < "$w/hash" || exit 2
[ "${#digest}" = 64 ] || exit 2
printf 'identity\tsource-sha256\t%s\nidentity\tformat\tyaml\n' "$digest" >> "$w/model"
if [ -n "$revision" ];then
 printf 'identity\tsource-revision\t' >> "$w/model"
 printf '%s' "$revision" | sh "$SELF/../format.sh" encode >> "$w/model"
 printf '\n' >> "$w/model"
fi
cat "$w/nodes" >> "$w/model"
printf 'end\t%s\n' "$(awk 'END {print NR-1}' "$w/model")" >> "$w/model"
awk -f "$SELF/../structured/validate.awk" "$w/model" || exit 2
pending=$(mktemp "$OUT.pending.XXXXXX")
cp "$w/model" "$pending"
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || exit 2
mv "$pending" "$OUT"
pending=;finished=1
