#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-concurrency-test.sh -- complete source-bound queue-property reports and independently consumable expected case catalogs.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
mode=check;model=;out=
while [ $# -gt 0 ];do
 case "$1" in
  --catalog)mode=catalog;shift;;
  --model|--out)[ $# -ge 2 ] || exit 2;case "$1" in --model)model=$2;;--out)out=$2;;esac;shift 2;;
  *)exit 2;;
 esac
done
[ -f "$model" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/concurrency-proof.XXXXXX");pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";if [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
cp "$model" "$w/model"
tr -d '\000' < "$w/model" > "$w/nonul";cmp -s "$w/model" "$w/nonul" || exit 2
awk -f "$SELF/../structured/validate.awk" "$w/model" || exit 2
awk -f "$SELF/concurrency-cases.awk" "$w/model" > "$w/events" || exit 2
sha() { shasum -a 256 < "$1" > "$w/hash" || return 2;read -r digest rest < "$w/hash" || return 2;printf '%s\n' "$digest"; }
model_hash=$(sha "$w/model")
source_hash=$(awk -F '\t' '$1=="identity" && $2=="source-sha256" {print $3}' "$w/model")
{
 printf 'schema\tshipyard-concurrency-cases/v1\nidentity\tsource-sha256\t%s\nidentity\tmodel-sha256\t%s\n' "$source_hash" "$model_hash"
 awk '{print "case\t" $0}' "$w/events"
 printf 'end\t%s\n' "$(awk 'END{print NR+2}' "$w/events")"
} > "$w/catalog"
rc=0
if [ "$mode" = catalog ];then report=$w/catalog
else
 awk -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/concurrency-check.awk" "$w/model" "$w/events" > "$w/rows" || rc=$?
 case "$rc" in 0|1);;*)exit 2;;esac
 catalog_hash=$(sha "$w/catalog")
 {
  printf 'schema\tshipyard-policy/v1\nidentity\tscope\tworkflow-concurrency\nidentity\tsource-sha256\t%s\nidentity\tmodel-sha256\t%s\nidentity\tcase-catalog-sha256\t%s\n' "$source_hash" "$model_hash" "$catalog_hash"
  cat "$w/rows"
  printf 'end\t%s\n' "$(awk 'END{print NR+4}' "$w/rows")"
 } > "$w/report"
 sh "$SELF/../format.sh" validate "$w/report" || exit 2
 awk -v catalog_hash="$catalog_hash" -v expected_exit="$rc" -f "$SELF/concurrency-result.awk" "$w/catalog" "$w/report" || exit 2
 report=$w/report
fi
pending=$(mktemp "$out.pending.XXXXXX");cp "$report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=;finished=1
exit "$rc"
