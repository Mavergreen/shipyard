#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-distribution-tier-test.sh -- measure the full source-owned final inventory, even for a feedback release plan.
set -eu
[ $# = 5 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
ROOT=$1; DIST=$2; CONTEXT=$3; SNAPSHOT=$4; WORK=$5
RESULTS=$WORK/artifact-results
: > "$RESULTS"
result() {
 printf 'result\t%s\t%s\tdist\t%s\t%s\n' "$@" >> "$RESULTS"
}
blocked() { result "$1" blocked "$2" "$3"; exit 2; }
sha() {
 shasum -a 256 < "$1" > "$WORK/hash" || return 2
 read -r digest rest < "$WORK/hash" || return 2
 printf '%s\n' "$digest"
}
receipt_verdict() {
 [ -f "$1" ] && [ ! -L "$1" ] && sh "$SELF/format.sh" validate "$1" || return 2
 awk -F '\t' -v rule="$2" -v expected="$3" '
  $1=="result" {results++;if($2 ~ rule && $3==expected)matched++}
  $1=="identity" && $2=="execution-authority" {authority++;if($3!="none")bad=1}
  END{exit !(results==1 && matched==1 && authority==1 && !bad)}
 ' "$1"
}
[ -d "$DIST" ] || blocked artifact-coherent 'distribution is unavailable' 'supply an existing --dist directory'
[ -f "$CONTEXT" ] && [ ! -L "$CONTEXT" ] ||
 blocked artifact-coherent 'release context is unavailable' 'supply the complete --release-context file'
cp "$CONTEXT" "$WORK/release-context" || exit 2
sh "$SELF/../release-plan.sh" --root "$ROOT" --context "$WORK/release-context" --out "$WORK/release-plan" ||
 blocked artifact-coherent 'release planning did not complete' 'restore the source-bound release metadata and complete context'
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
 *) blocked artifact-coherent 'native conformance could not measure the complete distribution' 'restore supported artifact types and native readers';;
esac
receipt_verdict "$WORK/conformance/observation.tsv" '^artifact-conformance$' "$verdict" &&
 cmp -s "$WORK/inventory" "$WORK/conformance/inventory.tsv" ||
 blocked artifact-coherent 'native conformance evidence is incomplete or stale' 'repeat native conformance with a stable complete distribution'
if [ "$status" = 1 ];then
 cat "$WORK/conformance/consumer.log" >&2
 result artifact-coherent fail 'native conformance rejected the complete distribution' 'fix the named conformance violations'
 exit 1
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
receipt_verdict "$WORK/compatibility/observation.tsv" '^(raw|packed)-program-compatibility$' "$verdict" &&
 cmp -s "$WORK/inventory" "$WORK/compatibility/inventory.tsv" ||
 blocked compat-symbols 'native compatibility evidence is incomplete or stale' 'repeat strict analysis with a stable complete distribution'
if [ "$status" = 1 ];then
 cat "$WORK/compatibility/stdout.log" "$WORK/compatibility/stderr.log" >&2
 result compat-symbols fail 'strict native compatibility rejected the complete program set' 'fix the named compatibility violations'
else
 result compat-symbols pass 'fresh strict native compatibility covered the complete program set' '-'
fi
printf 'identity\tartifact-release-plan-sha256\t%s\n' "$(sha "$WORK/release-plan")" >> "$RESULTS"
printf 'identity\tartifact-inventory-sha256\t%s\n' "$(sha "$WORK/inventory")" >> "$RESULTS"
awk -F '\t' '
 $1=="identity" && $2=="dist-content-sha256" {print "identity\tartifact-dist-sha256\t" $3}
 $1=="artifact" {n++}
 END{print "identity\tartifact-subject-count\t" n}
' "$WORK/inventory" >> "$RESULTS"
exit "$status"
