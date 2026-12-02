#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-expressions-test.sh -- freeze explicit typed producer facts; publish complete bound expression values without executing hooks.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
expression=;context=;out=;inspect=0
while [ $# -gt 0 ];do
 if [ "$1" = --inspect ];then inspect=1;shift;continue;fi
 [ $# -ge 2 ] || exit 2
 case "$1" in --expression)expression=$2;;--context)context=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -f "$expression" ] && { [ "$inspect" = 1 ] || [ -f "$context" ]; } && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-expression.XXXXXX");pending=;finished=0
trap 'rc=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
cp "$expression" "$w/expression"
if [ "$inspect" = 1 ];then printf '{}\n' > "$w/context";else cp "$context" "$w/context";fi
tr -d '\000' < "$w/expression" > "$w/nonul";cmp -s "$w/expression" "$w/nonul" || exit 2
sh "$SELF/../structured/read.sh" read-json "$w/context" --out "$w/context-model"
awk -f "$SELF/../structured/validate.awk" "$w/context-model"
awk -v inspection="$inspect" -v context="$w/context-model" -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/expression-main.awk" "$w/context-model" "$w/expression" > "$w/value" || exit 2
[ -s "$w/value" ] || exit 2
if [ "$inspect" = 1 ];then schema=shipyard-expression-references/v1;else schema=shipyard-expression/v1;fi
printf 'schema\t%s\n' "$schema" > "$w/result"
for kind in expression context;do
 shasum -a 256 < "$w/$kind" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'identity\t%s-sha256\t%s\n' "$kind" "$digest" >> "$w/result"
done
cat "$w/value" >> "$w/result"
printf 'end\t%s\n' "$(awk 'END {print NR-1}' "$w/result")" >> "$w/result"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/result" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
