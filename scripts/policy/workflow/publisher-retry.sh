#!/bin/sh
# platform: host-agnostic
#   usage: publisher-retry.sh [--contract ID] --workflow FILE --out NEW_REPORT
# spec: tests/policy-publisher-retry-test.sh -- verify closed retry outcomes on the shared publisher without running a release.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
rule=publish-retry-cleanup
if [ "${1-}" = --contract ];then
 [ $# -ge 2 ] || exit 2
 rule=$2;shift 2
fi
case "$rule" in publish-retry-cleanup|release-token-scoped-tag|existing-tag-refused|version-rechecked|release-assets-complete|notes-only-declared);;*)exit 2;;esac
[ "$#" = 4 ] && [ "$1" = --workflow ] && [ "$3" = --out ] || exit 2
workflow=$2;out=$4
[ -f "$workflow" ] && [ ! -L "$workflow" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-publisher-retry.XXXXXX");pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
cp "$workflow" "$w/workflow"
hash_file() { shasum -a 256 < "$1" > "$w/hash" || return 2;read -r hash rest < "$w/hash" || return 2;printf '%s\n' "$hash"; }
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
result() {
 printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$rule" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/report"
}
printf 'schema\tshipyard-policy/v1\nidentity\tworkflow-source-sha256\t%s\n' "$(hash_file "$w/workflow")" > "$w/report"
if ! sh "$SELF/model.sh" read "$w/workflow" --out "$w/model" > "$w/output" 2> "$w/error" ||
   ! sh "$SELF/../structured/bind-source.sh" "$w/model" "$w/workflow" yaml 2>> "$w/error";then
 status=2
 result blocked workflow "unsupported or incomplete publisher model: $(cat "$w/error")" 'restore supported complete workflow YAML'
else
 status=0
 awk -v check="$rule" -v expectations="$w/expectations" -f "$SELF/publisher-retry-cases.awk" -f "$SELF/publisher-version-cases.awk" -f "$SELF/publisher-assets-cases.awk" "$w/model" > "$w/contexts" 2> "$w/error" || status=$?
 case "$status" in
  0)
   if [ "$rule" = release-token-scoped-tag ];then
    while IFS= read -r attempt;do
     result pass "$attempt" 'release action uses the caller GitHub token in its contents-write job' '-'
    done < "$w/contexts"
   elif sh "$SELF/model.sh" evaluate --scope steps --model "$w/model" --contexts "$w/contexts" --out "$w/evaluation" > "$w/output" 2> "$w/error" &&
      [ -s "$w/evaluation" ];then
    model_hash=$(hash_file "$w/model");context_hash=$(hash_file "$w/contexts")
    awk -v rule="$rule" -v model_hash="$model_hash" -v context_hash="$context_hash" -f "$SELF/publisher-retry-result.awk" "$w/expectations" "$w/evaluation" > "$w/cases" || status=$?
    case "$status" in
    0|1)
     printf 'identity\tworkflow-model-sha256\t%s\nidentity\tscenario-input-sha256\t%s\n' "$model_hash" "$context_hash" >> "$w/report"
     sort "$w/cases" > "$w/ordered"
     tab=$(printf '\t')
     while IFS="$tab" read -r scenario verdict why;do
      case "$verdict:$rule" in
       pass:*)remedy=-;;
       *:existing-tag-refused)remedy='queue same-tag jobs and require the caller tag check before any release attempt';;
       *:version-rechecked)remedy='require the target-bound publishing version check before every release attempt';;
       *:notes-only-declared)remedy='require the checked-out publication target to authorize notes-only mode';;
       *:release-assets-complete)remedy='route every release attempt through complete asset and notes preparation';;
       *)remedy='restore retry and final cleanup eligibility';;
      esac
      result "$verdict" "$scenario" "$why" "$remedy"
     done < "$w/ordered" ;;
    *)status=2
      result blocked workflow 'publisher scenario evidence is incomplete or unbound' 'restore the complete native simulation' ;;
    esac
   else
    status=2
    result blocked workflow "publisher scenarios could not be evaluated: $(cat "$w/error")" 'restore supported publisher conditions and steps'
   fi ;;
  1)
   if [ "$rule" = release-token-scoped-tag ];then
    result fail workflow "$(cat "$w/error")" 'bind each publishing action to its caller GitHub token'
   elif [ "$rule" = existing-tag-refused ];then
    result fail workflow "$(cat "$w/error")" 'queue same-tag jobs and require the caller tag check before any release attempt'
   elif [ "$rule" = version-rechecked ];then
    result fail workflow "$(cat "$w/error")" 'require the target-bound publishing version check before every release attempt'
   elif [ "$rule" = notes-only-declared ];then
    result fail workflow "$(cat "$w/error")" 'require the checked-out publication target to authorize notes-only mode'
   elif [ "$rule" = release-assets-complete ];then
    result fail workflow "$(cat "$w/error")" 'route every release attempt through complete asset and notes preparation'
   else
    result fail workflow "$(cat "$w/error")" 'use three identical publication attempts with exact-tag cleanup'
   fi ;;
  *)status=2;result blocked workflow "$(cat "$w/error")" 'restore the supported shared publisher shape';;
 esac
fi
if ! cmp -s "$workflow" "$w/workflow";then
 status=2
 result blocked workflow 'publisher source changed during inspection' 'check one unchanged publisher version'
fi
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/../format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
