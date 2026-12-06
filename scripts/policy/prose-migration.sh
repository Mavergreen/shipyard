#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-prose-migration-test.sh -- classify reviewed source units and stage replacements only after recorded adoption.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=$SELF/../..;stage=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--stage)stage=$2;;*)exit 2;;esac
 shift 2
done
root=$(CDPATH='' cd "$root" && pwd -P)
source=$root/claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md
policy=$root/scripts/policy
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-prose-migration.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -rf "$pending"' EXIT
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
verify_inputs() (
 for input in "$source" "$policy/registry.tsv" "$policy/obligations.tsv" "$policy/inventory-reviews.tsv";do
  cmp -s "$input" "$w/${input##*/}" || exit 2
 done
)
verify_inputs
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
if [ -z "$stage" ];then cat "$w/report";exit;fi

case "$stage" in /*);;*)stage=$PWD/$stage;;esac
parent=$(CDPATH='' cd "$(dirname "$stage")" && pwd -P) || exit 2
stage=$parent/$(basename "$stage")
[ ! -e "$stage" ] && [ ! -L "$stage" ] || exit 2
awk -F '\t' '
 FILENAME==ARGV[1] {if($1=="result" && $3=="pass")encoded[$4]=1;next}
 FILENAME==ARGV[2] {first[$1]=$2;last[$1]=$3;next}
 {
  kind[$1]=$3;links[$1]=$4
  if($6=="adopted")adopted[++count]=$1
 }
 END {
  for(i=1;i<=count;i++) {
   key=adopted[i]
   if(!encoded[key] || !(key in first) || key~/^preamble:/)exit 2
   target=key
   while(kind[target]=="duplicate")target=links[target]
   print key "\t" first[key] "\t" last[key] "\t" links[target]
  }
  if(!count)exit 2
 }
' "$w/rows" "$w/spans" "$w/obligations.tsv" > "$w/retire" || {
 printf '%s\n' 'prose-migration: need adopted body passages with complete implemented bindings' >&2
 exit 2
}
pending=$(mktemp -d "$stage.pending.XXXXXX")
awk -F '\t' '
 BEGIN {
 code_label="`[A-Za-z_][^|`[:cntrl:]]*`"
 named_label="^\\| ([A-Za-z_][A-Za-z0-9_-]*|" code_label "( · " code_label ")*) \\|"
}
function lookups(rule_list, ids, count, i, value) {
  count=split(rule_list,ids,",")
  for(i=1;i<=count;i++)value=value (i==1?"":"<br>") "`shipyard-check --explain " ids[i] "`"
  return value
 }
 FILENAME==ARGV[1] {unit[$2]=$1;through[$2]=$3;rules[$2]=$4;next}
 FNR in unit {
  if($0~/^#+ /)exit 2
  marker="<!-- shipyard-policy retired " unit[FNR] " -->"
  if($0~/^\|/) {
   trailing=""
   # spec: tests/policy-prose-migration-test.sh -- keep original label offsets when an escaped pipe is literal text.
   table_row=$0
   if(table_row~/\\\\[|]/)table_row=""
   else gsub(/\\[|]/,"__",table_row)
   if(FNR==through[FNR] && match($0,/^\| [*][*][0-9]+[a-z]?(, [0-9]+[a-z]?)*[.][*][*] /)) {
    label=substr($0,1,RLENGTH)
   } else if(FNR==through[FNR] &&
             match(table_row,named_label)) {
    columns=split(table_row,cells,/\|/) - 2
    if(columns<2 || columns>4 || cells[columns+2]!="") {
     print "prose-migration: unsupported table columns for " unit[FNR] > "/dev/stderr"
     exit 2
    }
    label=substr($0,1,RLENGTH-1)
    for(i=2;i<columns;i++)trailing=trailing " |"
   } else {
    print "prose-migration: unsupported table row for " unit[FNR] > "/dev/stderr"
    exit 2
   }
   print label "| " lookups(rules[FNR]) " " marker " |" trailing
  } else if(match($0,/^[ \t]*[0-9]+[.] /)) {
   print substr($0,1,RLENGTH) lookups(rules[FNR]) " " marker
  } else print marker
  skip=through[FNR];next
 }
 FNR>skip {print}
' "$w/retire" "$w/SKILL.md" > "$pending/SKILL.md" || exit 2
awk -f "$SELF/source-units.awk" "$pending/SKILL.md" > "$w/staged-spans"
sh "$SELF/inventory-digests.sh" source "$pending/SKILL.md" "$w/staged-spans" > "$w/staged-digests"
awk -F '\t' '
 BEGIN{OFS="\t"}
 FILENAME==ARGV[1]{retire[$1]=1;next}
 FILENAME==ARGV[2]{if($4!="")rendered[$1]=$2;next}
 $1 in retire {
  $6="prose-retired"
  if($1 in rendered)$9=rendered[$1]
 }
 {print}
' "$w/retire" "$w/staged-digests" "$w/obligations.tsv" > "$pending/obligations.tsv"
: > "$w/review-digests"
tab=$(printf '\t')
while IFS="$tab" read -r key first last rules;do
 awk -F '\t' -v key="$key" '$1==key{print}' "$pending/obligations.tsv" > "$w/row"
 mapping=$(hash "$w/row")
 printf '%s\t%s\n' "$key" "$mapping" >> "$w/review-digests"
done < "$w/retire"
awk -F '\t' 'BEGIN{OFS="\t"} FILENAME==ARGV[1]{digest[$1]=$2;next} $1 in digest{$3=digest[$1];$4="pending";$5="-"} {print}' \
 "$w/review-digests" "$w/inventory-reviews.tsv" > "$pending/inventory-reviews.tsv"
sh "$SELF/registry.sh" validate --source "$pending/SKILL.md" --registry "$policy/registry.tsv" \
 --ledger "$pending/obligations.tsv" > /dev/null || exit 2
verify_inputs
sh "$SELF/snapshot.sh" --tree --root "$pending" --out "$w/staged-tree"
[ ! -e "$stage" ] && [ ! -L "$stage" ] || exit 2
mv "$pending" "$stage"
nested=$stage/${pending##*/};pending=
# spec: tests/policy-prose-migration-test.sh -- POSIX mv can nest the copy if another directory appeared.
if [ -L "$stage" ] ||
   ! sh "$SELF/snapshot.sh" --tree --root "$stage" --out "$w/published-tree" ||
   ! cmp -s "$w/staged-tree" "$w/published-tree";then
  if [ ! -L "$stage" ] && [ -d "$nested" ] && [ ! -L "$nested" ] &&
     sh "$SELF/snapshot.sh" --tree --root "$nested" --out "$w/nested-tree" &&
     cmp -s "$w/staged-tree" "$w/nested-tree";then
    pending=$nested
  fi
  printf '%s\n' 'prose-migration: published stage differs from the prepared retirement tree' >&2
  exit 2
fi
printf 'Staged retirement and pending review records in %s\n' "$stage"
