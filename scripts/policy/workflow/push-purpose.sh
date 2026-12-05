#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-push-purpose-test.sh -- read the exact source trigger and scoped cleanup intent from a bound push proposal.
set -eu
LC_ALL=C;GIT_GRAFT_FILE=/dev/null;export LC_ALL GIT_GRAFT_FILE
W=$(CDPATH='' cd "$(dirname "$0")" && pwd -P);P=$W/..
[ "$#" = 7 ] || exit 2
root=$1;snapshot=$2;base=$3;revision=$4;ref=$5;repository=$6;intent=$7
[ "$base" != "$revision" ] && [ -f "$intent" ] && [ ! -L "$intent" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/push-purpose.XXXXXX");trap 'rm -rf "$w"' EXIT
cp "$intent" "$w/intent"
tr -d '\000' < "$w/intent" > "$w/no-nul";cmp -s "$w/intent" "$w/no-nul" || exit 2
awk -F '\t' -v base="$base" -v revision="$revision" -v ref="$ref" -v repository="$repository" '
 BEGIN{OFS="\t"}
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-push-purpose/v1")bad=1;next}
 {
  if(done)bad=1
  if($1=="end") {if(NF!=2 || $2!="8")bad=1;done=1;next}
  if(NF!=3 || $1!="identity" || $2!~/^(repository|base-revision|revision|ref|kind|workflow|cleanup-ref|purpose)$/ ||
     $3=="" || $3~/[\001-\037\177]/ || ($2 in item))bad=1
  item[$2]=$3;n++
 }
 END{
  if(bad || !done || n!=8 || item["repository"]!=repository || ("x" item["base-revision"])!=("x" base) ||
     ("x" item["revision"])!=("x" revision) || item["ref"]!=ref || item["kind"]!~/^(source-change|empty-probe)$/ ||
     item["workflow"]!~/^[.]github\/workflows\/[A-Za-z0-9._-]+[.](yml|yaml)$/ || item["purpose"]!~/[^ ]/)exit 2
  print item["kind"],item["workflow"],item["cleanup-ref"],item["purpose"]
 }' "$w/intent" > "$w/data"
tab=$(printf '\t')
IFS="$tab" read -r kind path cleanup purpose < "$w/data" || exit 2
origin=$(sh "$P/git-read.sh" "$root" github-repository) || exit 2
[ "$(printf '%s' "$origin" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$repository" | tr '[:upper:]' '[:lower:]')" ] || exit 2
previous_tree=$(sh "$P/git-read.sh" "$root" rev-parse --verify "$base^{tree}") || exit 2
proposed_tree=$(sh "$P/git-read.sh" "$root" rev-parse --verify "$revision^{tree}") || exit 2
case "$kind" in
 source-change)
  [ "$cleanup" = - ] && [ "$previous_tree" != "$proposed_tree" ] || exit 2
  detail="source change, $purpose"
  next='review the named workflow result for this push';;
 empty-probe)
  case "$ref" in refs/heads/main)exit 2;;refs/heads/?*);;*)exit 2;;esac
  parents=$(sh "$P/git-read.sh" "$root" show --no-patch --no-show-signature --no-notes '--format=%P' "$revision" --) || exit 2
  [ "$cleanup" = "$ref" ] && [ "$previous_tree" = "$proposed_tree" ] && [ "$parents" = "$base" ] || exit 2
  detail="empty probe, $purpose"
  next="review the result and arrange deletion of $cleanup after the CI probe";;
esac
sh "$P/git-read.sh" "$root" diff --no-color --name-only --no-renames "$base" "$revision" -- > "$w/paths" || exit 2
awk '/^"/ {bad=1} END{exit bad?2:0}' "$w/paths" || exit 2
sh "$P/freeze-input.sh" "$root" "$snapshot" "$path" "$w/workflow" || exit 2
sh "$W/model.sh" read "$w/workflow" --revision "$revision" --out "$w/model" || exit 2
sh "$W/applicable.sh" --model "$w/model" --event push --ref "$ref" --paths "$w/paths" > "$w/applicable" || exit 2
awk -F '\t' '$1=="applicable" && $2=="yes" {n++} END{exit n!=1}' "$w/applicable" || exit 2
printf '%s\t%s\t%s\n' "$path" "$detail" "$next"
