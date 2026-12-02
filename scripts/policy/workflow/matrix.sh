#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-matrix-test.sh -- bind complete typed declaration expansion to model, explicit facts and actual policy bytes.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
model=;job=;context=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --model)model=$2;;--job)job=$2;;--context)context=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -f "$model" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
printf '%s\n' "$job" | awk '/^[A-Za-z_][A-Za-z_0-9-]*$/ {ok=1} END{exit !ok}' || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/matrix-model.XXXXXX");pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
code=$(sh "$SELF/../code-digest.sh")
cp "$model" "$w/model"
tr -d '\000' < "$w/model" > "$w/nonul";cmp -s "$w/model" "$w/nonul" || exit 2
awk -f "$SELF/../structured/validate.awk" "$w/model"
if [ -n "$context" ];then cp "$context" "$w/context";else printf '{}\n' > "$w/context";fi
sh "$SELF/../structured/read.sh" read-json "$w/context" --out "$w/context-model"
awk -v model="$w/model" -v context="$w/context-model" -v job="$job" -v base="$/jobs/$job/strategy/matrix" -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/matrix-library.awk" -f "$SELF/matrix-main.awk" "$w/context-model" "$w/model" > "$w/rows" || exit 2
printf 'schema\tshipyard-workflow-matrix/v1\nidentity\tscope\tdeclaration-expansion-only\nidentity\tjob\t%s\nidentity\tpolicy-code-sha256\t%s\n' "$job" "$code" > "$w/report"
for kind in model context;do
 shasum -a 256 < "$w/$kind" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'identity\t%s-sha256\t%s\n' "$kind" "$digest" >> "$w/report"
done
cat "$w/rows" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
[ "$code" = "$(sh "$SELF/../code-digest.sh")" ] || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
