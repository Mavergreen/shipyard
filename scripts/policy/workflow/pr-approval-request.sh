#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-pr-approval-request-test.sh -- prepare a PR-only protected check request without authenticating any approval.
set -eu
LC_ALL=C;export LC_ALL
W=$(CDPATH='' cd "$(dirname "$0")" && pwd -P);P=$W/..
[ "$#" = 9 ] || exit 2
root=$1;snapshot=$2;base=$3;revision=$4;repository=$5;repository_id=$6;ref=$7;sampled=$8;evidence=$9
[ "$ref" = refs/heads/main ] && [ "$base" != "$revision" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/pr-approval-request.XXXXXX");trap 'rm -rf "$w"' EXIT
for name in intent.tsv checks.json;do
 source=$evidence/$name
 [ -f "$source" ] && [ ! -L "$source" ] || exit 2
 cp "$source" "$w/$name" || exit 2
done
tr -d '\000' < "$w/intent.tsv" > "$w/no-nul";cmp -s "$w/intent.tsv" "$w/no-nul" || exit 2
awk -v mode=intent -v repository="$repository" -v base="$base" -v revision="$revision" -v sampled="$sampled" \
 -f "$W/pr-approval-request.awk" "$w/intent.tsv" > "$w/intent" || exit 2
tab=$(printf '\t')
IFS="$tab" read -r head path reason < "$w/intent" || exit 2
origin=$(sh "$P/git-read.sh" "$root" github-repository) || exit 2
[ "$(printf '%s' "$origin" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$repository" | tr '[:upper:]' '[:lower:]')" ] || exit 2
sh "$P/git-read.sh" "$root" proposed-branch-ref "$head" || exit 2
sh "$P/git-read.sh" "$root" linear-ancestor "$base" "$revision" || exit 2
sh "$P/git-read.sh" "$root" diff --no-color --name-only --no-renames "$base" "$revision" -- > "$w/paths" || exit 2
awk '/^"/ {bad=1} END{exit bad?2:0}' "$w/paths" || exit 2
stem=${path##*/};stem=${stem%.*};context="required ($stem)"
printf '%s\n' "$context" > "$w/expected"
sh "$P/../required-checks.sh" --snapshot "$snapshot" "$root" > "$w/declared" || exit 2
grep -qxF "$context" "$w/declared" || exit 2
awk -F '\t' '
 $1=="subject" && $2~/^[.]github\/workflows\/[^\/]+[.](yml|yaml)$/ {
  if($2!~/^[.]github\/workflows\/[A-Za-z0-9._-]+[.](yml|yaml)$/)bad=1
  else print $2
 }
 END{exit bad?2:0}' "$snapshot" > "$w/workflows"
selected=0
while IFS= read -r workflow;do
 sh "$P/freeze-input.sh" "$root" "$snapshot" "$workflow" "$w/workflow" || exit 2
 sh "$W/model.sh" read "$w/workflow" --revision "$revision" --out "$w/model" || exit 2
 chosen=0;[ "$workflow" != "$path" ] || chosen=1
 awk -v mode=model -v selected="$chosen" -v context="$context" -f "$W/pr-approval-request.awk" "$w/model" || exit 2
 if [ "$chosen" = 1 ];then
  selected=1
  sh "$W/applicable.sh" --model "$w/model" --event pull_request --ref "$head" --base-ref "$ref" \
   --paths "$w/paths" > "$w/pr" || exit 2
  awk -F '\t' '$1=="applicable" && $2=="yes" {n++} END{exit n!=1}' "$w/pr" || exit 2
 fi
 rm "$w/workflow" "$w/model"
done < "$w/workflows"
[ "$selected" = 1 ] || exit 2
sh "$P/structured/read.sh" read-json "$w/checks.json" --out "$w/checks" || exit 2
awk -v expected_file="$w/expected" -f "$P/remote-required-status.awk" "$w/checks" > "$w/effective" || exit 2
[ "$(cat "$w/effective")" = present ] || exit 2
awk -v mode=checks -v repository_id="$repository_id" -v context="$context" -f "$W/pr-approval-request.awk" "$w/checks" || exit 2
shasum -a 256 < "$w/checks.json" > "$w/hash" && read -r checks_hash rest < "$w/hash" || exit 2
printf '%s\t%s\t%s\t%s\t%s\n' "$head" "$path#required" "$context" "$checks_hash" "$reason"
