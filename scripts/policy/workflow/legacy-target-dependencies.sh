#!/bin/sh
# platform: host-agnostic
# spec: tests/check-family-conventions-5-test.sh -- legacy package acceptance reads direct jobs and one local reusable workflow.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
names=no
ordinary_acceptance=1
if [ "${1:-}" = --vm-check-names ];then names=yes;ordinary_acceptance=0;shift;fi
[ "$#" -eq 1 ] && [ -f "$1" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/legacy-target-dependencies.XXXXXX")
trap 'rm -rf "$w"' EXIT
read_roles() {
 rm -f "$w/model"
 sh "$SELF/model.sh" read "$1" --out "$w/model" &&
 sh "$SELF/../structured/bind-source.sh" "$w/model" "$1" yaml &&
 awk -v rule=legacy-check-29 -v ordinary_acceptance="$ordinary_acceptance" -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" \
  -f "$SELF/target-gap.awk" "$w/model"
}
read_roles "$1" > "$w/entry" || exit 2
if [ "$names" = yes ];then
 # spec: tests/repo-topics-test.sh -- show the exact GitHub check display names for the same typed one-hop VM jobs.
 awk -F '\t' '
  BEGIN {OFS=FS}
  FILENAME==ARGV[1] {
   if($2~/^[$]\/jobs\/[^\/]+\/name$/) {
    split($2,path,"/");job=path[3]
    if($1!="scalar" || $3!="string" || $4~/%(09|0A|0D)/)invalid[job]=1
    else display[job]=$4
   }
   next
  }
  $1=="job" {jobs[++count]=$2}
  $1=="vm" {vm[$2]=1}
  $1=="local" {local[$2]=$3}
  END {
   for(i=1;i<=count;i++) {
    job=jobs[i]
    if(!(job in vm) && !(job in local))continue
    if(job in invalid)exit 2
    name=display[job]!=""?display[job]:job
    if(job in vm)print "vm",name
    else print "local",name,local[job]
   }
  }
 ' "$w/model" "$w/entry" || exit 2
 exit 0
fi
: > "$w/local-vms"
tab=$(printf '\t')
while IFS="$tab" read -r kind job target;do
 [ "$kind" = local ] && [ -f "$target" ] || continue
 read_roles "$target" > "$w/local" || exit 2
 if awk -F '\t' '$1=="vm" {found=1} END{exit !found}' "$w/local";then
  printf 'vm\t%s\n' "$job" >> "$w/local-vms"
 fi
done < "$w/entry"
awk -F '\t' '
 $1=="job" {jobs[++count]=$2;if($2=="publish")fallback=1}
 $1=="vm" {vm[$2]=1}
 $1=="publisher" {publishers[++published]=$2}
 $1=="needs" {needs[$2,$3]=1}
 END {
  names=""
  for(i=1;i<=count;i++)if(jobs[i] in vm)names=names (names==""?"":",") jobs[i]
  if(names=="") {print "novm";exit}
  if(!published && fallback)publishers[++published]="publish"
  if(!published) {print "nopub",names;exit}
  for(i=1;i<=published;i++) {
   publisher=publishers[i];required=0
   for(v in vm)if((publisher SUBSEP v) in needs)required=1
   if(!required)print "unneeded",publisher,names
  }
 }' "$w/entry" "$w/local-vms"
