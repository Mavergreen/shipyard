#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-macos-booking-test.sh -- enumerate potentially scheduled hosted macOS jobs for a bound push and reconcile explicit estimates.
set -eu
LC_ALL=C;export LC_ALL
W=$(CDPATH='' cd "$(dirname "$0")" && pwd -P);P=$W/..
[ "$#" = 7 ] || exit 2
root=$1;snapshot=$2;base=$3;revision=$4;ref=$5;repository=$6;estimates=$7
[ -f "$estimates" ] && [ ! -L "$estimates" ] || exit 3
w=$(mktemp -d "${TMPDIR:-/tmp}/macos-booking.XXXXXX");trap 'rm -rf "$w"' EXIT
cp "$estimates" "$w/minutes" || exit 3
tr -d '\000' < "$w/minutes" > "$w/no-nul";cmp -s "$w/minutes" "$w/no-nul" || exit 3
origin=$(sh "$P/git-read.sh" "$root" github-repository) || exit 2
[ "$(printf '%s' "$origin" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$repository" | tr '[:upper:]' '[:lower:]')" ] || exit 2
sh "$P/git-read.sh" "$root" diff --no-color --name-only --no-renames "$base" "$revision" -- > "$w/paths" || exit 2
awk '/^"/ {bad=1} END{exit bad?2:0}' "$w/paths" || exit 2
awk -F '\t' '
 $1=="subject" && $2~/^[.]github\/workflows\/[^\/]+[.](yml|yaml)$/ {
  if($2!~/^[.]github\/workflows\/[A-Za-z0-9._-]+[.](yml|yaml)$/)bad=1
  else print $2
 }
 END{exit bad?2:0}' "$snapshot" > "$w/entries"
: > "$w/jobs"
while IFS= read -r entry;do
 sh "$P/freeze-input.sh" "$root" "$snapshot" "$entry" "$w/entry.yml" || exit 2
 sh "$W/model.sh" read "$w/entry.yml" --revision "$revision" --out "$w/entry" || exit 2
 sh "$W/applicable.sh" --model "$w/entry" --event push --ref "$ref" --paths "$w/paths" > "$w/applicability" || exit 2
 answer=$(awk -F '\t' '$1=="applicable" && $2~/^(yes|no)$/ {v=$2;n++} END{if(n!=1)exit 2;print v}' "$w/applicability") || exit 2
 rm "$w/entry.yml" "$w/entry"
 [ "$answer" = yes ] || continue
 sh "$W/closure.sh" --root "$root" --snapshot "$snapshot" --entry "$entry" --out "$w/closure" || exit 2
 awk -F '\t' '$1=="call" {print}' "$w/closure/manifest.tsv" > "$w/graph"
 awk -F '\t' 'BEGIN{OFS="\t"} $1=="workflow" {print $2,$5}' "$w/closure/manifest.tsv" > "$w/models"
 tab=$(printf '\t')
 while IFS="$tab" read -r path model;do
  awk -v path="$path" 'BEGIN{OFS="\t"} {print "node",path,$0}' "$w/closure/$model" >> "$w/graph"
 done < "$w/models"
 awk -v entry="$entry" -f "$W/macos-booking-jobs.awk" "$w/graph" >> "$w/jobs" || exit 2
 rm -r "$w/closure"
done < "$w/entries"
sort "$w/jobs" > "$w/sorted-jobs"
awk -F '\t' '
 BEGIN {OFS="\t"}
 FILENAME==ARGV[1] {if(NF!=2 || ($1 in runner))bad=1;runner[$1]=$2;order[++jobs]=$1;next}
 FNR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-macos-booking-minutes/v1")bad=1;schema=1;next}
 {
  if(final)bad=1
  if($1=="end") {if(NF!=2 || $2!~/^(0|[1-9][0-9]*)$/ || $2+0!=estimates+0)bad=1;final=1;next}
  if(NF!=4 || $1!="job" || !($2 in runner) || $3!=runner[$2] || $4!~/^[1-9][0-9]*$/ || ($2 in minutes))bad=1
  minutes[$2]=$4;estimates++
 }
 END{
  if(bad || !schema || !final || jobs+0!=estimates+0)exit 3
  for(i=1;i<=jobs;i++) {key=order[i];print key,runner[key],minutes[key]}
 }' "$w/sorted-jobs" "$w/minutes"
