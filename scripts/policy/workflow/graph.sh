#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-graph-test.sh -- bind local call instances and declared outputs in explicit job-condition simulations.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
root=;snapshot=;entry=;closure=;contexts=;scope=job-conditions;out=;contracts=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--entry)entry=$2;;--closure)closure=$2;;--contexts)contexts=$2;;--scope)scope=$2;;--out)out=$2;;--contracts)contracts=$2;;*)exit 2;;esac
 shift 2
done
case "$scope" in job-conditions)scope_name=local-job-condition-simulation;;steps)scope_name=local-step-simulation;;required-gates)scope_name=local-required-gate-simulation;;signing-key-isolation)scope_name=local-signing-key-isolation-simulation;;workflow-contracts)scope_name=local-workflow-contract-simulation;;publish-rebuilds)scope_name=local-publish-rebuilds-simulation;;publish-eligible)scope_name=local-publish-eligibility-simulation;;required-skip-policy)scope_name=local-required-skip-simulation;;tree-clean-paired)scope_name=local-tree-clean-paired-simulation;;*)exit 2;;esac
[ -f "$contexts" ] && [ -d "$root" ] && [ -f "$snapshot" ] && [ -d "$closure" ] && [ -n "$entry" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-graph.XXXXXX");pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
code=$(sh "$SELF/../code-digest.sh") || exit 2
cp "$snapshot" "$w/snapshot"
sh "$SELF/validate-closure.sh" --root "$root" --snapshot "$w/snapshot" --entry "$entry" --closure "$closure" --out "$w/verified" || exit 2
awk -F '\t' '$1=="workflow" {print $5}' "$w/verified/manifest.tsv" > "$w/models"
cp "$contexts" "$w/contexts"
sh "$SELF/../structured/read.sh" read-json "$w/contexts" --out "$w/context-model" || exit 2
awk -f "$SELF/../structured/validate.awk" "$w/context-model" || exit 2
bindings_file=/dev/null
if [ "$scope" = workflow-contracts ] || [ "$scope" = tree-clean-paired ] || [ "$scope" = publish-rebuilds ] || [ "$scope" = required-skip-policy ] || [ "$scope" = publish-eligible ];then
 sh "$SELF/graph-bindings.sh" --root "$root" --snapshot "$w/snapshot" --entry "$entry" --closure "$w/verified" --contracts "$contracts" --out "$w/bindings" || exit 2
 bindings_file=$w/bindings
fi
tree_helper=
if [ "$scope" = tree-clean-paired ];then
 if [ ! -L "$root/scripts" ] && [ ! -L "$SELF/../../assert-tree-clean.sh" ] &&
    sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" scripts/assert-tree-clean.sh "$w/tree-helper" &&
    cmp -s "$w/tree-helper" "$SELF/../../assert-tree-clean.sh";then
  shasum -a 256 < "$w/tree-helper" > "$w/hash";read -r tree_helper rest < "$w/hash"
 fi
fi
producer_file=$w/producers
: > "$producer_file"
if [ "$scope" != job-conditions ];then
 while IFS= read -r model;do
  workflow=$(awk -F '\t' -v model="$model" '$1=="workflow" && $5==model {print $2}' "$w/verified/manifest.tsv")
  awk -F '\t' -v source="$workflow" '$1=="scalar" && $2~/^\$\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ && $3=="string" && $4=="./.github/actions/required-gate" {split($2,p,"/");print "producer\t" source "\t" p[3] "\t" p[5] "\trequired-gate/v1"}' "$w/verified/$model" >> "$producer_file"
 done < "$w/models"
 if [ -s "$producer_file" ];then
  sh "$SELF/producer.sh" --root "$root" --snapshot "$w/snapshot" --contract required-gate/v1 --out "$w/producer-source" || exit 2
  shasum -a 256 < "$w/producer-source" > "$w/hash";read -r producer_sha rest < "$w/hash"
  printf 'identity\tproducer-source-sha256\t%s\n' "$producer_sha" >> "$producer_file"
 fi
fi
trigger_file=$w/publish-triggers
: > "$trigger_file"
if [ "$scope" = publish-eligible ];then
 entry_model=$(awk -F '\t' '$1=="identity" && $2=="entry" {entry=$3} $1=="workflow" && $2==entry {print $5;n++} END{exit n!=1}' "$w/verified/manifest.tsv")
 sh "$SELF/publish-cases.sh" "$w/verified/$entry_model" "$w/context-model" > "$trigger_file" || exit 2
fi
set -- "$w/context-model" "$w/verified/manifest.tsv" "$bindings_file" "$producer_file" "$trigger_file"
while IFS= read -r model;do set -- "$@" "$w/verified/$model";done < "$w/models"
rc=0
SHIPYARD_GRAPH_MANIFEST=$w/verified/manifest.tsv SHIPYARD_GRAPH_BUNDLE=$w/verified SHIPYARD_GRAPH_CONTEXT=$w/context-model SHIPYARD_GRAPH_SCOPE=$scope SHIPYARD_GRAPH_BINDINGS=$bindings_file SHIPYARD_GRAPH_PRODUCERS=$producer_file SHIPYARD_GRAPH_TRIGGERS=$trigger_file SHIPYARD_TREE_CLEAN_HELPER=$tree_helper \
 awk -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/input-library.awk" -f "$SELF/matrix-library.awk" -f "$SELF/../required-gate-library.awk" -f "$SELF/producer-library.awk" -f "$SELF/step-library.awk" -f "$SELF/proof-library.awk" -f "$SELF/tree-clean-paired.awk" -f "$SELF/required-skip.awk" -f "$SELF/publish-eligibility.awk" -f "$SELF/graph.awk" "$@" > "$w/rows" || rc=$?
case "$rc" in 0|1);;*)exit 2;;esac
[ -s "$w/rows" ] || exit 2
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current" || exit 2
cmp -s "$w/snapshot" "$w/current" || exit 2
[ "$code" = "$(sh "$SELF/../code-digest.sh")" ] || exit 2
[ -z "$tree_helper" ] || cmp -s "$w/tree-helper" "$SELF/../../assert-tree-clean.sh" || exit 2
shasum -a 256 < "$w/verified/manifest.tsv" > "$w/hash";read -r closure_sha rest < "$w/hash"
printf 'schema\tshipyard-workflow-graph/v1\nidentity\tscope\t%s\nidentity\tclosure-sha256\t%s\nidentity\tpolicy-code-sha256\t%s\n' "$scope_name" "$closure_sha" "$code" > "$w/report"
shasum -a 256 < "$w/contexts" > "$w/hash";read -r contexts_sha rest < "$w/hash"
printf 'identity\tcontexts-sha256\t%s\n' "$contexts_sha" >> "$w/report"
if [ "$scope" = workflow-contracts ] || [ "$scope" = tree-clean-paired ] || [ "$scope" = publish-rebuilds ] || [ "$scope" = required-skip-policy ] || [ "$scope" = publish-eligible ];then
 shasum -a 256 < "$w/bindings" > "$w/hash";read -r bindings_sha rest < "$w/hash"
 printf 'identity\toperation-bindings-sha256\t%s\n' "$bindings_sha" >> "$w/report"
fi
if [ -n "$tree_helper" ];then printf 'identity\tassert-tree-clean-sha256\t%s\n' "$tree_helper" >> "$w/report";fi
if [ -s "$producer_file" ];then
 shasum -a 256 < "$producer_file" > "$w/hash";read -r producer_bindings_sha rest < "$w/hash"
 printf 'identity\tproducer-bindings-sha256\t%s\n' "$producer_bindings_sha" >> "$w/report"
fi
cat "$w/rows" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=;finished=1
exit "$rc"
