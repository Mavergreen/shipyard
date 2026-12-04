#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-distribution-tier-test.sh -- measure the full source-owned final inventory, even for a feedback release plan.
set -eu
[ $# = 5 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/../lib/artifact-measurement-rules.sh"
ROOT=$1; DIST=$2; CONTEXT=$3; SNAPSHOT=$4; WORK=$5
RESULTS=$WORK/artifact-results
printf 'schema\tshipyard-policy/v1\n' > "$RESULTS"
result() {
 printf 'result\t%s\t%s\tdist\t%s\t%s\n' "$@" >> "$RESULTS"
}
finish() {
 count=$(awk 'END{print NR-1}' "$RESULTS") || exit 2
 printf 'end\t%s\n' "$count" >> "$RESULTS"
 exit "$1"
}
blocked() { result "$1" blocked "$2" "$3"; finish 2; }
sha() {
 shasum -a 256 < "$1" > "$WORK/hash" || return 2
 read -r digest rest < "$WORK/hash" || return 2
 printf '%s\n' "$digest"
}
receipt_verdict() {
 [ -f "$1" ] && [ ! -L "$1" ] && sh "$SELF/format.sh" validate "$1" || return 2
 awk -F '\t' -v rule="$2" -v expected="$3" -v count="$4" '
  $1=="result" {results++;if($2 ~ rule && $3==expected)matched++}
  $1=="identity" && $2=="execution-authority" {authority++;if($3!="none")bad=1}
  END{exit !(results==count && matched==1 && authority==1 && !bad)}
 ' "$1"
}
[ -d "$DIST" ] || blocked artifact-coherent 'distribution is unavailable' 'supply an existing --dist directory'
[ -f "$CONTEXT" ] && [ ! -L "$CONTEXT" ] ||
 blocked artifact-coherent 'release context is unavailable' 'supply the complete --release-context file'
cp "$CONTEXT" "$WORK/release-context" || exit 2
sh "$SELF/../release-plan.sh" --root "$ROOT" --context "$WORK/release-context" \
 --require-repository-origin --out "$WORK/release-plan" ||
 blocked artifact-coherent 'release planning did not complete' 'restore source-bound release metadata and context matching the GitHub origin'
source_digest=$(sha "$SNAPSHOT") || exit 2
awk -F '\t' -v digest="$source_digest" '$1=="identity" && $2=="source-snapshot-sha256" && $3==digest {found=1} END{exit !found}' "$WORK/release-plan" ||
 blocked artifact-coherent 'source changed between checkout and release planning' 'repeat the check with stable sources'
sh "$SELF/artifact-inventory.sh" --root "$ROOT" --plan "$WORK/release-plan" --dist "$DIST" --out "$WORK/inventory" ||
 blocked artifact-coherent 'complete final distribution inventory is unavailable' 'supply every source-planned release artifact with no extra subjects'
status=0
sh "$SELF/artifact-observation.sh" produce --root "$ROOT" --plan "$WORK/release-plan" --dist "$DIST" --evidence "$WORK/conformance" || status=$?
case "$status" in
 0) verdict=pass;;
 1) verdict=fail;;
 *)
  for log in producer consumer;do
   if [ -f "$WORK/conformance/$log.log" ];then cat "$WORK/conformance/$log.log" >&2;fi
  done
  blocked producer-complete 'native conformance could not complete fact production and validation' 'restore supported artifact types and native readers';;
esac
conformance_result_count=$(awk -v measured_rules="$artifact_measurement_rules" 'BEGIN {print 1+split(measured_rules,rules," ")}') || exit 2
receipt_verdict "$WORK/conformance/observation.tsv" '^artifact-conformance$' "$verdict" "$conformance_result_count" &&
 cmp -s "$WORK/inventory" "$WORK/conformance/inventory.tsv" &&
 awk -F '\t' '
  $1=="identity" && $2=="producer-status" {n++; if($3!="0")bad=1}
  END{exit !(n==1 && !bad)}
 ' "$WORK/conformance/observation.tsv" ||
 blocked producer-complete 'native conformance evidence is incomplete or stale' 'repeat native conformance with a stable complete distribution'
result producer-complete pass 'complete native fact stream verified against the final distribution inventory' '-'
awk -F '\t' -v measured_rules="$artifact_measurement_rules" '
 BEGIN {n=split(measured_rules,rules," ");for(i=1;i<=n;i++)measured[rules[i]]=1}
 $1=="result" && ($2 in measured) {print}
' "$WORK/conformance/observation.tsv" >> "$RESULTS"
if awk -F '\t' '$1=="result" && $3=="exempt-with-record" {exempt=1} END{exit !exempt}' "$WORK/conformance/observation.tsv";then
 sed -n '/DECLARED DEVIATION/p' "$WORK/conformance/consumer.log" >&2
fi
if [ "$status" = 1 ];then
 cat "$WORK/conformance/consumer.log" >&2
 result artifact-coherent fail 'native conformance rejected the complete distribution' 'fix the named conformance violations'
 finish 1
fi
result artifact-coherent pass 'fresh native conformance covered the complete final distribution' '-'
status=0
sh "$SELF/compatibility-observation.sh" produce --root "$ROOT" --plan "$WORK/release-plan" \
 --dist "$DIST" --artifact-evidence "$WORK/conformance" --evidence "$WORK/compatibility" || status=$?
case "$status" in
 0) verdict=pass;;
 1) verdict=fail;;
 *) blocked compat-symbols 'strict native compatibility could not measure the complete program set' 'restore the pinned analyzers and supported source/artifact inputs';;
esac
receipt_verdict "$WORK/compatibility/observation.tsv" '^(raw|packed)-program-compatibility$' "$verdict" 1 &&
 cmp -s "$WORK/inventory" "$WORK/compatibility/inventory.tsv" ||
 blocked compat-symbols 'native compatibility evidence is incomplete or stale' 'repeat strict analysis with a stable complete distribution'
if [ "$status" = 1 ];then
 cat "$WORK/compatibility/stdout.log" "$WORK/compatibility/stderr.log" >&2
 result compat-symbols fail 'strict native compatibility rejected the complete program set' 'fix the named compatibility violations'
else
 result compat-symbols pass 'fresh strict native compatibility covered the complete program set' '-'
fi
plan_digest=$(sha "$WORK/release-plan") || exit 2
inventory_digest=$(sha "$WORK/inventory") || exit 2
conformance_digest=$(sha "$WORK/conformance/observation.tsv") || exit 2
compatibility_digest=$(sha "$WORK/compatibility/observation.tsv") || exit 2
printf 'identity\tartifact-release-plan-sha256\t%s\nidentity\tartifact-inventory-sha256\t%s\n' \
 "$plan_digest" "$inventory_digest" >> "$RESULTS"
printf 'identity\tartifact-conformance-sha256\t%s\nidentity\tartifact-compatibility-sha256\t%s\n' \
 "$conformance_digest" "$compatibility_digest" >> "$RESULTS"
awk -F '\t' '
 $1=="identity" && $2=="dist-content-sha256" {print "identity\tartifact-dist-sha256\t" $3}
 $1=="artifact" {n++}
 END{print "identity\tartifact-subject-count\t" n}
' "$WORK/inventory" >> "$RESULTS"
finish "$status"
