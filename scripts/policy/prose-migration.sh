#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-prose-migration-test.sh -- classify exact reviewed source units by their complete registry bindings.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
case "$#" in
 0)root=$SELF/../..;;
 2)[ "$1" = --root ] || exit 2;root=$2;;
 *)exit 2;;
esac
root=$(CDPATH='' cd "$root" && pwd -P)
source=$root/claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md
policy=$root/scripts/policy
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-prose-migration.XXXXXX");trap 'rm -rf "$w"' EXIT
for input in "$source" "$policy/registry.tsv" "$policy/obligations.tsv" "$policy/inventory-reviews.tsv";do
 [ -f "$input" ] && [ ! -L "$input" ] || exit 2
 cp "$input" "$w/${input##*/}"
done
sh "$SELF/review-inventory.sh" --source "$w/SKILL.md" --registry "$policy/registry.tsv" \
 --ledger "$w/obligations.tsv" --reviews "$w/inventory-reviews.tsv" --evidence-root "$root" >&2 || exit 2
cmp -s "$w/registry.tsv" "$policy/registry.tsv" || exit 2
awk -f "$SELF/source-units.awk" "$w/SKILL.md" > "$w/spans"
awk -F '\t' '
 function result(status,key,observed,followup, position) {
  position=(key in span ? "lines " span[key] : "preserved ledger unit")
  printf "result\tskill-prose-migration\t%s\t%s\t%s, %s\t%s\n",status,key,position,observed,followup
 }
 /^[[:space:]]*#/ || NF==0 {next}
 FILENAME==ARGV[1] {state[$1]=$8;next}
 FILENAME==ARGV[2] {span[$1]=$2 "-" $3;next}
 {unit[++units]=$1;kind[$1]=$3;links[$1]=$4;phase[$1]=$6}
 END {
  for(i=1;i<=units;i++) {
   key=unit[i];target=key;hops=0
   while((target in kind) && kind[target]=="duplicate") {
    target=links[target]
    if(++hops>=units)exit 2
   }
   if(!(target in kind))exit 2
   if(phase[key]=="prose-retired") {
    result("not-applicable",key,"prose retirement is already recorded","-")
   } else if(kind[target]!="action") {
    result("not-applicable",key,"source has " kind[target] " disposition","-")
   } else {
    missing="";count=split(links[target],ids,",")
    for(j=1;j<=count;j++)if(state[ids[j]]!="implemented")missing=missing (missing==""?"":",") ids[j]
    authority=(key==target?"":" via " target)
    if(missing!="")
     result("blocked",key,"planned contracts " missing authority,"implement all mapped contracts before retiring this prose")
    else
     result("pass",key,"implemented contracts " links[target] authority,"verify host coverage and adoption before retiring this prose")
   }
  }
  if(!units)exit 2
 }
' "$w/registry.tsv" "$w/spans" "$w/obligations.tsv" > "$w/rows"
for input in "$source" "$policy/registry.tsv" "$policy/obligations.tsv" "$policy/inventory-reviews.tsv";do
 cmp -s "$input" "$w/${input##*/}" || exit 2
done
hash() { shasum -a 256 < "$1" > "$w/hash";read -r checksum rest < "$w/hash";printf '%s\n' "$checksum"; }
source_sha=$(hash "$w/SKILL.md")
registry_sha=$(hash "$w/registry.tsv")
ledger_sha=$(hash "$w/obligations.tsv")
review_sha=$(hash "$w/inventory-reviews.tsv")
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tskill-prose-encoding-review\nidentity\texecution-authority\tnone\n'
 printf 'identity\tsource-sha256\t%s\nidentity\tregistry-sha256\t%s\nidentity\tledger-sha256\t%s\n' "$source_sha" "$registry_sha" "$ledger_sha"
 printf 'identity\treview-sha256\t%s\n' "$review_sha"
 cat "$w/rows"
 printf 'end\t%s\n' "$(awk 'END{print NR+6}' "$w/rows")"
} > "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report"
