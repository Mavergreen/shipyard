#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-events-test.sh -- publish complete source/context-bound job-condition simulation; unresolved producers block.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
model=;contexts=;out=;scope=job-conditions;root=;snapshot=;contracts=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --model)model=$2;;--contexts)contexts=$2;;--out)out=$2;;--scope)scope=$2;;--root)root=$2;;--snapshot)snapshot=$2;;--contracts)contracts=$2;;*)exit 2;;esac
 shift 2
done
case "$scope" in job-conditions|steps|signing-key-isolation|workflow-contracts);;*)exit 2;;esac
[ -f "$model" ] && [ -f "$contexts" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-evaluate.XXXXXX");pending=;finished=0
trap 'rc=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
cp "$model" "$w/model";cp "$contexts" "$w/contexts"
tr -d '\000' < "$w/model" > "$w/nonul";cmp -s "$w/model" "$w/nonul" || exit 2
awk -f "$SELF/../structured/validate.awk" "$w/model"
sh "$SELF/../structured/read.sh" read-json "$w/contexts" --out "$w/context-model"
awk -f "$SELF/../structured/validate.awk" "$w/context-model"
bindings_file=/dev/null
if [ "$scope" = workflow-contracts ];then
 sh "$SELF/bindings.sh" --root "$root" --snapshot "$snapshot" --model "$w/model" --contracts "$contracts" --out "$w/bindings"
 bindings_file=$w/bindings
fi
rc=0
awk -v bindings="$bindings_file" -v scope="$scope" -v context="$w/context-model" -v model="$w/model" -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/../required-gate-library.awk" -f "$SELF/producer-library.awk" -f "$SELF/step-library.awk" -f "$SELF/proof-library.awk" -f "$SELF/evaluate.awk" "$w/context-model" "$w/model" "$bindings_file" > "$w/rows" || rc=$?
case "$rc" in 0|1);;*)exit 2;;esac
[ -s "$w/rows" ] || exit 2
printf 'schema\tshipyard-workflow-evaluation/v1\nidentity\tscope\t%s\n' "$scope" > "$w/result"
for kind in model contexts;do
 shasum -a 256 < "$w/$kind" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'identity\t%s-sha256\t%s\n' "$kind" "$digest" >> "$w/result"
done
if [ "$scope" = workflow-contracts ];then
 shasum -a 256 < "$w/bindings" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'identity\toperation-bindings-sha256\t%s\n' "$digest" >> "$w/result"
fi
cat "$w/rows" >> "$w/result"
printf 'end\t%s\n' "$(awk 'END {print NR-1}' "$w/result")" >> "$w/result"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/result" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
exit "$rc"
