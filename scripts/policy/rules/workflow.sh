#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-syntax-test.sh -- executable workflow syntax enforcement uses the sole native reader for complete tracked and candidate subjects.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
case "${1:-}" in workflow-duplicate-keys|release-concurrency|no-tag-trigger|checkout-credentials-scoped|version-wrapper-tracked|history-complete|workflow-mentions-comment-boundary);;*)exit 2;;esac
id=$1;shift
root=;snapshot=;kind=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-syntax.XXXXXX");trap 'rm -rf "$w"' EXIT
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode;}
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$2" "$(field "$3")" "$(field "$4")" >> "$w/results";}
wrapper_source=missing
if [ "$id" = version-wrapper-tracked ];then
 if sh "$SELF/freeze-input.sh" "$root" "$snapshot" build/version.sh "$w/wrapper";then wrapper_source=tracked
 elif awk -F '\t' '$1=="subject" && $2=="build/version.sh" && $7=="tracked" {found=1} END{exit !found}' "$snapshot";then wrapper_source=unavailable
 fi
fi
inspect_workflow_wrapper() {
 awk -f "$SELF/workflow/wrapper-invocations.awk" "$w/model" > "$w/wrapper-runs" || return 2
 opaque=0
 while IFS="$tab" read -r location command;do
  printf '%s' "$command" | sh "$SELF/format.sh" decode > "$w/wrapper-shell" || return 2
  awk -f "$SELF/../host-tools.awk" -v check=version-wrapper-use "$w/wrapper-shell" > "$w/wrapper-calls" || return 2
  if [ -s "$w/wrapper-calls" ];then
   if [ "$location" = root ];then return 0;fi
   opaque=1
  fi
 done < "$w/wrapper-runs"
 [ "$opaque" = 0 ] || return 2
 return 1
}
inspect_history() {
 awk -v history=1 -f "$SELF/workflow/wrapper-invocations.awk" "$w/model" > "$w/version-runs" || return 2
 : > "$w/version-observations"
 while IFS="$tab" read -r step cwd command;do
  printf '%s' "$command" | sh "$SELF/format.sh" decode > "$w/version-shell" || return 2
  awk -v check=history-version-use -f "$SELF/../host-tools.awk" "$w/version-shell" > "$w/version-calls" || return 2
  HISTORY_STEP=$step HISTORY_CWD=$cwd awk '{print ENVIRON["HISTORY_STEP"] "\t" ENVIRON["HISTORY_CWD"] "\t" $0}' "$w/version-calls" >> "$w/version-observations" || return 2
 done < "$w/version-runs"
 awk -f "$SELF/workflow/history-checkouts.awk" "$w/model" "$w/version-observations" > "$w/history-results" || return 2
 while IFS="$tab" read -r verdict line why;do
  case "$verdict" in
   pass)remedy=-;;
   fail)remedy='check out the version source first with fetch-depth 0';;
   blocked)remedy='declare the source path and its successful full-history checkout';;
   *)return 2;;
  esac
  result "$verdict" "$path:$line" "$why" "$remedy"
 done < "$w/history-results"
}
awk -F '\t' -v id="$id" '
 $1=="subject" {
  workflow=($2~/^[.]github\/workflows\/[^\/]+[.](yml|yaml)$/)
  composite=($2~/^[.]github\/actions\/.+\/action[.]ya?ml$/)
  if((workflow && (id!="release-concurrency" || $2~/^[.]github\/workflows\/release[.]ya?ml$/)) ||
     (id=="checkout-credentials-scoped" && composite))print $2 "\t" $3
 }
' "$snapshot" > "$w/subjects"
n=0;tab=$(printf '\t')
if [ "$id" = version-wrapper-tracked ] && [ "$wrapper_source" != missing ];then
 : > "$w/subjects"
 if [ "$wrapper_source" = tracked ];then
  result pass build/version.sh 'the canonical wrapper is tracked regular source' '-'
 else
  result blocked build/version.sh 'the tracked wrapper is unavailable or changed' 'restore the unchanged regular wrapper source'
 fi
fi
while IFS="$tab" read -r path type;do
 n=$((n+1))
 if [ "$type" != file ];then
  result blocked "$path" 'workflow source is not a regular file' 'replace the workflow link with supported regular source';continue
 fi
 if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/source" --allow-candidate;then
  result blocked "$path" 'workflow source is unavailable or changed' 'restore the complete source snapshot';continue
 fi
 if [ "$id" = workflow-mentions-comment-boundary ];then
  if sh "$SELF/workflow/legacy-presence.sh" "$w/source" > "$w/presence" 2> "$w/error";then
   result pass "$path" 'workflow presence is derived from typed uses, actual shell commands, and their arguments' -
  else
   result blocked "$path" 'workflow operation presence could not be read from complete source' 'restore supported workflow YAML and direct shell operations'
  fi
  rm -f "$w/source"
  continue
 fi
 if sh "$SELF/workflow/model.sh" read "$w/source" --out "$w/model" > "$w/out" 2> "$w/error" && sh "$SELF/structured/bind-source.sh" "$w/model" "$w/source" yaml 2>> "$w/error";then
  if [ "$id" = workflow-duplicate-keys ];then
   result pass "$path" 'strict native YAML parse rejects duplicate keys' '-'
  elif [ "$id" = checkout-credentials-scoped ];then
   if awk -f "$SELF/workflow/checkout-credentials.awk" "$w/model" > "$w/credentials" &&
      awk -F '\t' 'NF!=3 || $1!~/^(pass|fail|blocked|not-applicable)$/ || $2!~/^[0-9]+$/ || $3=="" {bad=1} END{exit bad || !NR}' "$w/credentials";then
    while IFS="$tab" read -r verdict line why;do
     if [ "$line" = 0 ];then subject=$path;else subject=$path:$line;fi
     case "$verdict" in
      pass|not-applicable)remedy=-;;
      fail)remedy='set with.persist-credentials to false; supply write credentials to the explicit operation';;
      blocked)remedy='declare a supported literal checkout action and credential input';;
     esac
     result "$verdict" "$subject" "$why" "$remedy"
    done < "$w/credentials"
   else
    result blocked "$path" 'native checkout-credential inspection did not complete' 'restore the complete credential predicate'
   fi
  elif [ "$id" = version-wrapper-tracked ];then
   wrapper_rc=0;inspect_workflow_wrapper || wrapper_rc=$?
   case "$wrapper_rc" in
    0)result fail "$path" 'the workflow calls build/version.sh without a tracked wrapper' 'commit build/version.sh and ignore build outputs without hiding wrapper source' ;;
    1): ;;
    *)result blocked "$path" 'cannot establish the shell or working directory for a wrapper call' 'use a source-bound root shell invocation or commit the canonical wrapper' ;;
   esac
  elif [ "$id" = history-complete ];then
   if ! inspect_history;then
    result blocked "$path" 'native version-history inspection did not complete' 'restore a complete source-bound workflow reader'
   fi
  elif [ "$id" = no-tag-trigger ];then
   tag_rc=0
   awk -f "$SELF/workflow/no-tag-trigger.awk" "$w/model" > "$w/tag-result" 2> "$w/error" || tag_rc=$?
   if ! awk 'NF{n++} END{exit NR!=1 || n!=1}' "$w/tag-result" || [ ! -s "$w/tag-result" ];then
    result blocked "$path" 'native tag-trigger inspection did not complete' 'restore the complete native trigger predicate'
   else
    case "$tag_rc" in
     0) result pass "$path" "$(cat "$w/tag-result")" '-' ;;
     1) result fail "$path" "$(cat "$w/tag-result")" 'use branch-only push or dispatch; remove tags and tags-ignore' ;;
     *) result blocked "$path" "$(cat "$w/tag-result")" 'restore a supported explicit event/filter structure' ;;
    esac
   fi
  else
   query_rc=0
   if sh "$SELF/workflow/model.sh" concurrency --catalog --model "$w/model" --out "$w/catalog" > "$w/out" 2> "$w/error";then
    sh "$SELF/workflow/model.sh" concurrency --model "$w/model" --out "$w/proof" > "$w/out" 2> "$w/error" || query_rc=$?
    case "$query_rc" in
     0|1)
      if shasum -a 256 < "$w/catalog" > "$w/hash" && read -r catalog_hash rest < "$w/hash" && sh "$SELF/format.sh" validate "$w/proof" 2>> "$w/error" && awk -v catalog_hash="$catalog_hash" -v expected_exit="$query_rc" -f "$SELF/workflow/concurrency-result.awk" "$w/catalog" "$w/proof" 2>> "$w/error";then
       awk -F '\t' -v prefix="$path" 'BEGIN{OFS="\t"} $1=="result" {$4=prefix ":" $4;print}' "$w/proof" >> "$w/results"
      else result blocked "$path" "queue proof is incomplete or unbound: $(cat "$w/error")" 'restore the complete native queue-property checker and expected case catalog';fi ;;
     *) result blocked "$path" "queue identity cannot be proven: $(cat "$w/error")" 'use the canonical ref/run-ID concurrency contract or extend its registered proof adapter' ;;
    esac
   else result blocked "$path" "queue event coverage is unavailable: $(cat "$w/error")" 'restore a closed source event set and supported caller context';fi
  fi
 else
  result blocked "$path" "$(cat "$w/error")" 'restore valid unchanged workflow source and the complete matching native reader'
 fi
 rm -f "$w/source" "$w/model" "$w/catalog" "$w/proof"
done < "$w/subjects"
if [ "$id" = version-wrapper-tracked ];then
 [ -s "$w/results" ] || result not-applicable build/version.sh 'no tracked wrapper or direct root-workflow invocation' '-'
elif [ "$id" = history-complete ];then
 [ -s "$w/results" ] || result not-applicable . 'no recognized version-history calls in workflow shell steps' '-'
else
 [ "$n" != 0 ] || result not-applicable . 'no applicable workflow source subjects for this contract' '-'
fi
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
case "$mode" in
 git)sh "$SELF/snapshot.sh" --root "$root" --out "$w/current";;
 export)sh "$SELF/snapshot.sh" --root "$root" --export-manifest "$snapshot" --out "$w/current";;
 *)exit 2;;
esac
if ! cmp -s "$snapshot" "$w/current";then result blocked . 'source changed during workflow syntax inspection' 'check a fresh complete source snapshot';fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
