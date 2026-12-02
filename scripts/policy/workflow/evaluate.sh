#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-events-test.sh -- publish complete source/context-bound job-condition simulation; unresolved producers block.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
model=;contexts=;out=;scope=job-conditions
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --model)model=$2;;--contexts)contexts=$2;;--out)out=$2;;--scope)scope=$2;;*)exit 2;;esac
 shift 2
done
case "$scope" in job-conditions|steps|signing-key-isolation);;*)exit 2;;esac
[ -f "$model" ] && [ -f "$contexts" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-evaluate.XXXXXX");pending=;finished=0
trap 'rc=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
cp "$model" "$w/model";cp "$contexts" "$w/contexts"
tr -d '\000' < "$w/model" > "$w/nonul";cmp -s "$w/model" "$w/nonul" || exit 2
awk -f "$SELF/../structured/validate.awk" "$w/model"
sh "$SELF/../structured/read.sh" read-json "$w/contexts" --out "$w/context-model"
awk -f "$SELF/../structured/validate.awk" "$w/context-model"
rc=0
awk -v scope="$scope" -v context="$w/context-model" -v model="$w/model" -f "$SELF/expressions.awk" -f "$SELF/evaluate.awk" "$w/context-model" "$w/model" > "$w/rows" || rc=$?
case "$rc" in 0|1);;*)exit 2;;esac
[ -s "$w/rows" ] || exit 2
printf 'schema\tshipyard-workflow-evaluation/v1\nidentity\tscope\t%s\n' "$scope" > "$w/result"
for kind in model contexts;do
 shasum -a 256 < "$w/$kind" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'identity\t%s-sha256\t%s\n' "$kind" "$digest" >> "$w/result"
done
cat "$w/rows" >> "$w/result"
printf 'end\t%s\n' "$(awk 'END {print NR-1}' "$w/result")" >> "$w/result"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/result" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
exit "$rc"
