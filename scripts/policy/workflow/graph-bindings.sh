#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-graph-contracts-test.sh -- each reachable workflow's executable steps require complete reviewed source-bound roles.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
[ $# = 12 ] && [ "$1" = --root ] && [ "$3" = --snapshot ] && [ "$5" = --entry ] && [ "$7" = --closure ] && [ "$9" = --contracts ] && [ "${11}" = --out ] || exit 2
root=$2;snapshot=$4;entry=$6;closure=$8;contracts=${10};out=${12}
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/graph-bindings.XXXXXX");pending=;trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
sh "$SELF/validate-closure.sh" --root "$root" --snapshot "$snapshot" --entry "$entry" --closure "$closure" --out "$w/closure" || exit 2
encoded=$(printf '%s' "$contracts" | sh "$SELF/../format.sh" encode)
sh "$SELF/../freeze-input.sh" "$root" "$snapshot" "$encoded" "$w/index"
sh "$SELF/../structured/read.sh" read-json "$w/index" --out "$w/index-model"
awk -F '\t' '
 $1=="map" {if($2!="$")bad=1;root++;next}
 $1=="list" {bad=1;next}
 $1=="scalar" {if($3!="string" || $2!~/^\$\/[^\/]+$/ || $4=="")bad=1;p=substr($2,3);gsub(/~1/,"/",p);gsub(/~0/,"~",p);print p "\t" $4;n++}
 END{if(bad || root!=1 || !n)exit 2}' "$w/index-model" > "$w/entries" || exit 2
printf 'schema\tshipyard-workflow-graph-bindings/v1\n' > "$w/report"
shasum -a 256 < "$w/index" > "$w/hash";read -r digest rest < "$w/hash"
printf 'identity\tcontracts-index-sha256\t%s\n' "$digest" >> "$w/report"
awk -F '\t' '$1=="workflow" {print $2 "\t" $5}' "$w/closure/manifest.tsv" > "$w/workflows"
: > "$w/used";tab=$(printf '\t')
while IFS="$tab" read -r source model;do
 if ! awk -F '\t' '$1=="map" && $2~/^\$\/jobs\/[^\/]+\/steps\/[0-9]+$/ {found=1} END{exit !found}' "$w/closure/$model";then continue;fi
 contract_ep=$(awk -F '\t' -v source="$source" '$1==source {print $2;n++} END{if(n!=1)exit 2}' "$w/entries") || exit 2
 contract=$(printf '%s' "$contract_ep" | sh "$SELF/../format.sh" decode)
 sh "$SELF/bindings.sh" --root "$root" --snapshot "$snapshot" --model "$w/closure/$model" --contracts "$contract" --closure "$w/closure" --entry "$entry" --out "$w/binding" || exit 2
 shasum -a 256 < "$w/binding" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'workflow\t%s\t%s\n' "$source" "$digest" >> "$w/report"
 awk -F '\t' -v source="$source" '$1=="classification" {print "classification\t" source "\t" $2 "\t" $3 "\t" $4}' "$w/binding" >> "$w/report"
 printf '%s\n' "$source" >> "$w/used";rm "$w/binding"
done < "$w/workflows"
awk -F '\t' 'FILENAME==ARGV[1] {used[$1]=1;next} !($1 in used) {bad=1} END{exit bad?2:0}' "$w/used" "$w/entries" || exit 2
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
pending=$(mktemp "$out.pending.XXXXXX")
cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
