#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-target-gap-test.sh -- an exact gap documents incomplete coverage without waiving the publish gate.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
rule=${1-}
case "$rule" in target-gap-scoped|target-required);;*)exit 2;;esac
shift
root=;snapshot=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind);;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/target-gap.XXXXXX")
trap 'rm -rf "$w"' EXIT
check_after=0
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
report() {
 if [ "$check_after" = 1 ] && [ "$1" != not-applicable ] && [ "$1" != blocked ];then
  mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot") || exit 2
  case "$mode" in
   git)sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" > "$w/after-log" 2>&1 || :;;
   export)sh "$SELF/snapshot.sh" --root "$root" --export-manifest "$snapshot" --out "$w/after" > "$w/after-log" 2>&1 || :;;
   *)exit 2;;
  esac
  if ! cmp -s "$snapshot" "$w/after";then
   set -- blocked "$2" 'source changed during on-target coverage inspection' 'check a fresh complete source snapshot'
  fi
 fi
 printf 'schema\tshipyard-policy/v1\nresult\t%s\t%s\t%s\t%s\t%s\nend\t1\n' \
  "$rule" "$1" "$2" "$(field "$3")" "$(field "$4")"
 exit 0
}
blocked() { report blocked "$1" "$2" 'restore complete workflow source and its supported local declaration'; }
check_after=1
: > "$w/gaps"
if awk -F '\t' '$1=="subject" && $2=="INGREDIENTS.md" {found=1} END{exit !found}' "$snapshot";then
 sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/INGREDIENTS.md" --allow-candidate ||
  blocked INGREDIENTS.md 'cannot read the declared coverage scope from the source snapshot'
 if ! sh "$SELF/../deviations.sh" "$w" > "$w/deviations" 2> "$w/error";then
  if grep -q '^deviations.sh: "on-target' "$w/error";then
   report fail INGREDIENTS.md "$(cat "$w/error")" 'use one exact coverage part or document a complete on-target exemption'
  fi
  blocked INGREDIENTS.md 'the deviation stream is incomplete'
 fi
 awk '$1=="on-target" {print}' "$w/deviations" > "$w/gaps"
elif [ "$rule" = target-gap-scoped ];then
 report not-applicable . 'no on-target declaration in the source snapshot' -
fi
if [ "$rule" = target-gap-scoped ] && [ ! -s "$w/gaps" ];then
 report not-applicable INGREDIENTS.md 'no on-target deviation' -
fi
if awk '$2=="*" {found=1} END{exit !found}' "$w/gaps";then
 why=$(awk '$2=="*" {sub(/^on-target [*] /, "");print;exit}' "$w/gaps")
 if awk '$2=="*" {
  line=tolower($0)
  if(line~/no .* (job|test|acceptance).* yet|not yet|temporar(y|ily)/ && line!~/exit:[[:space:]]*[^[:space:];]/)bad=1
 } END{exit !bad}' "$w/gaps";then
  report fail INGREDIENTS.md 'the temporary on-target exemption is missing its exit condition' 'record the exit condition of the temporary exemption'
 fi
 report exempt-with-record INGREDIENTS.md "$why" '-'
fi
entry=$(awk -F '\t' '$1=="subject" && $2~/^[.]github\/workflows\/release[.]ya?ml$/ {print $2}' "$snapshot") || exit 2
[ -n "$entry" ] || report fail INGREDIENTS.md 'scoped coverage gaps leave the release-local 10.9 job required' 'declare a release workflow with a required Mavericks guest job'
case "$entry" in .github/workflows/release.yml|.github/workflows/release.yaml);;*)blocked INGREDIENTS.md 'more than one workflow claims the release entry';;esac
inspect() {
 path=$1;prefix=$2;callable=$3
 sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/$prefix.yml" --allow-candidate &&
 sh "$SELF/workflow/model.sh" read "$w/$prefix.yml" --out "$w/$prefix.model" &&
 sh "$SELF/structured/bind-source.sh" "$w/$prefix.model" "$w/$prefix.yml" yaml &&
 awk -v source="$path" -v required_callable="$callable" -f "$SELF/workflow/calls.awk" "$w/$prefix.model" > "$w/$prefix.calls" &&
 awk -v rule="$rule" -v callable="$callable" -f "$SELF/structured/json-library.awk" -f "$SELF/workflow/expressions.awk" \
    -f "$SELF/workflow/target-gap.awk" "$w/$prefix.model" > "$w/$prefix.roles"
}
if ! inspect "$entry" entry 0 > "$w/read-log" 2>&1;then
 blocked "$entry" 'cannot verify release-local Mavericks acceptance and direct publish dependencies'
fi
n=0;tab=$(printf '\t')
while IFS="$tab" read -r type job target line;do
 [ "$type" = local ] || continue
 n=$((n+1))
 if ! inspect "$target" "callee-$n" 1 > "$w/read-log" 2>&1;then
  blocked "$target" 'cannot verify the release workflow’s local call target'
 fi
 if awk -F '\t' '
  $1=="vm" {guest[$2]=1}
  $1=="optional" {optional[$2]=1}
  END{for(id in guest)if(!(id in optional))exit 0;exit 1}
 ' "$w/callee-$n.roles";then
  printf 'vm\t%s\n' "$job" >> "$w/entry.roles" || exit 2
 fi
done < "$w/entry.calls"
verdict=0
awk -F '\t' '
 $1=="vm" {vm[$2]=1}
 $1=="publisher" {publishers[$2]=1;published++}
 $1=="job" && $2=="publish" {fallback=1}
 $1=="needs" {needs[$2 SUBSEP $3]=1}
 $1=="optional" {optional[$2]=1}
 $1=="publisher-bypasses" {bypasses[$2]=1}
 $1=="publisher-opaque" {opaque[$2]=1}
 END {
   if(!published && fallback) {publishers["publish"]=1;published=1}
   if(!published)exit 1
   for(p in publishers) {
     required=0
     for(v in vm)if((p SUBSEP v) in needs && !(v in optional))required=1
     if(!required || (p in bypasses))exit 1
     if(p in opaque)uncertain=1
   }
   if(uncertain)exit 2
 }' "$w/entry.roles" || verdict=$?
if [ "$verdict" = 2 ];then
 blocked "$entry" 'a publisher has an unsupported explicit dependency status guard'
elif [ "$verdict" != 0 ];then
 if [ "$rule" = target-gap-scoped ];then
  report fail "$entry" 'scoped gaps do not waive release-local 10.9 acceptance' 'make each publisher directly need a job using Mavergreen/mavericks-vm in release or its local workflow'
 fi
 report fail "$entry" 'a publisher can run without successful release-local Mavericks acceptance' 'make each publisher require a job using Mavergreen/mavericks-vm in release or its local workflow'
fi
if [ "$rule" = target-required ];then
 report pass "$entry" 'every publisher directly needs a required job with a release-local Mavericks VM step' -
fi
parts=$(awk '{printf "%s%s", (NR>1 ? ", " : ""), $2}' "$w/gaps") || exit 2
report pass "$entry" "the publisher directly needs Mavericks acceptance; recorded gaps are $parts" '-'
