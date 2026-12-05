#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-ingredient-propagation-test.sh -- provide an offline source-bound result for the shared repackage transport.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 4 ] && [ "$1" = --workflow ] && [ "$3" = --out ] || exit 2
source=$2;out=$4
[ -f "$source" ] && [ ! -L "$source" ] && [ -n "$out" ] &&
 [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-repackage-propagation.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
cp "$source" "$w/source"
shasum -a 256 < "$w/source" > "$w/hash"
read -r digest rest < "$w/hash"
status=0
if sh "$SELF/model.sh" read "$w/source" --out "$w/model" > "$w/log" 2> "$w/error" &&
   sh "$SELF/../structured/bind-source.sh" "$w/model" "$w/source" yaml 2>> "$w/error";then
 awk -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/repackage-propagation.awk" "$w/model" 2> "$w/error" || status=$?
else
 status=2
 printf 'the shared workflow could not be bound to a complete native source model\n' > "$w/error"
fi
if ! cmp -s "$w/source" "$source";then
 status=2
 printf 'the workflow source changed during inspection\n' > "$w/error"
fi
case "$status" in
 0)verdict=pass;reason='the shared ingredient decision exclusively controls a caller-token workflow dispatch to main';remedy=-;;
 3)status=1;verdict=fail;reason=$(cat "$w/error");remedy='restore the main push, shared decision, and exact workflow dispatch';;
 *)status=2;verdict=blocked;reason=$(cat "$w/error");remedy='restore complete supported source for the shared repackage workflow';;
esac
[ -n "$reason" ] || reason='the native repackage transport inspection could not complete'
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
printf 'schema\tshipyard-policy/v1\nidentity\tworkflow-source-sha256\t%s\nresult\tingredient-propagation\t%s\tworkflow\t%s\t%s\nend\t2\n' \
 "$digest" "$verdict" "$(field "$reason")" "$(field "$remedy")" > "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
