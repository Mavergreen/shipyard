#!/bin/sh
# platform: host-agnostic
# spec: tests/test-evidence-test.sh -- verify complete execution records against fresh inputs, selected subjects and actual producer logs.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
evidence_scripts=$SELF
[ "${1-}" = verify ] || exit 2
shift
evidence_root=$PWD;evidence_plan=;evidence_dir=;dist=;out=;evidence_artifacts=;evidence_dist=;evidence_ctest_json=;evidence_prepared=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --prepared)evidence_prepared=$2;;--root)evidence_root=$2;;--plan)evidence_plan=$2;;--evidence)evidence_dir=$2;;--dist)dist=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$evidence_root" ] && [ -f "$evidence_plan" ] && [ -d "$evidence_dir" ] && [ -d "$dist" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
evidence_root=$(CDPATH='' cd "$evidence_root" && pwd -P)
. "$SELF/policy/test-evidence-library.sh"
evidence_prepare_path || exit 2
evidence_dir=$(CDPATH='' cd "$evidence_dir" && pwd -P)
evidence_dist=$dist
if [ -e "$evidence_dir/ctest.json" ] || [ -L "$evidence_dir/ctest.json" ];then evidence_ctest_json=$evidence_dir/ctest.json;fi
if [ -e "$evidence_dir/artifact-bindings.tsv" ] || [ -L "$evidence_dir/artifact-bindings.tsv" ];then evidence_artifacts=$evidence_dir/artifact-bindings.tsv;fi
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$evidence_root/"*)exit 2;;esac
evidence_work=$(mktemp -d "${TMPDIR:-/tmp}/test-evidence-verify.XXXXXX");pending=
trap 'rc=$?;rm -rf "$evidence_work";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
cp "$evidence_plan" "$evidence_work/plan"
evidence_plan=$evidence_work/plan
[ -f "$evidence_dir/plan.tsv" ] && [ ! -L "$evidence_dir/plan.tsv" ] && cmp -s "$evidence_plan" "$evidence_dir/plan.tsv" || exit 2
evidence_context || exit 2
evidence_verified_dist=$evidence_dist_hash
evidence_records || exit 2
[ -d "$evidence_dir/logs" ] && [ ! -L "$evidence_dir/logs" ] || exit 2
awk -F '\t' '$1=="observation" {print}' "$evidence_dir/results.tsv" > "$evidence_work/observations"
printf 'schema\tshipyard-policy/v1\nidentity\tscope\tverified-test-evidence\nidentity\tplan-sha256\t%s\nidentity\texecution-authority\tnone\n' "$(evidence_hash "$evidence_plan")" > "$evidence_work/report"
awk -F '\t' '$1=="identity" {print} $1=="observation" && $3=="deferred" {printf "deferred\t%s\t%s\n",$2,$6} $1=="prerequisite" {printf "deferred\t%s\t%s\n",$2,$4}' "$evidence_plan" >> "$evidence_work/report"
printf 'identity\tevidence-stream-sha256\t%s\nidentity\tdist-tree-sha256\t%s\n' "$(evidence_hash "$evidence_dir/results.tsv")" "$evidence_dist_hash" >> "$evidence_work/report"
status=0;bats_count=0;bats_incomplete=0;shell_count=0;shell_crashes=0;tab=$(printf '\t')
while IFS="$tab" read -r record suite reported rc entry_hash args_hash input_hash log_hash log;do
 [ -f "$evidence_dir/$log" ] && [ ! -L "$evidence_dir/$log" ] && [ "$(evidence_hash "$evidence_dir/$log")" = "$log_hash" ] || exit 2
 encoded_entry=$(awk -F '\t' -v suite="$suite" '$1=="observation" && $2==suite {print $8}' "$evidence_plan")
 entry=$(printf '%s' "$encoded_entry" | sh "$SELF/policy/format.sh" decode) || exit 2
 case "$suite" in
  ctest:*)actual=$(evidence_classify_ctest "$suite" "$rc" "$evidence_dir/$log") || exit 2;;
  *)
   actual=$(sh "$SELF/run-repo-tests.sh" --classify "$entry" "$rc" "$evidence_dir/$log") || exit 2
   shell_count=$((shell_count+1))
   shell_result=$(sh "$SELF/run-repo-tests.sh" --inspect-crash "$entry" "$evidence_dir/$log") || exit 2
   case "$shell_result" in
    clean);;
    crash)shell_crashes=$((shell_crashes+1));;
    *)exit 2;;
   esac
   case "$entry" in
    *.bats)
     bats_count=$((bats_count+1))
     bats_result=$(sh "$SELF/run-repo-tests.sh" --inspect-bats "$evidence_dir/$log") || exit 2
     case "$bats_result" in
      pass|fail);;
      incomplete)bats_incomplete=$((bats_incomplete+1));;
      *)exit 2;;
     esac;;
   esac;;
 esac
 [ "$actual" = "$reported" ] || exit 2
 [ "$actual" = pass ] || status=1
done < "$evidence_work/observations"
# spec: tests/test-evidence-host-test.sh -- verification must not publish if its execution context changes while consuming logs.
evidence_context || exit 2
[ "$evidence_verified_dist" = "$evidence_dist_hash" ] || { evidence_fail 'dist changed during verification';exit 2; }
bats_verdict=not-applicable;bats_message='no Bats suite selected'
if [ "$bats_count" -gt 0 ];then
 bats_verdict=pass;bats_message="complete Bats case accounting in $bats_count selected suite(s)"
 if [ "$bats_incomplete" -gt 0 ];then
  bats_verdict=fail;bats_message="missing or incomplete Bats output in $bats_incomplete of $bats_count selected suite(s)"
 fi
fi
printf 'result\tbats-required\t%s\tselected-observations\t%s\t%s\n' \
 "$bats_verdict" "$bats_message" 'ensure Bats executes every selected Bats suite and emits complete TAP' >> "$evidence_work/report"
crash_verdict=not-applicable;crash_message='no selected shell observations'
if [ "$shell_count" -gt 0 ];then
 crash_verdict=pass;crash_message="checked shell completion in $shell_count selected suite(s)"
 if [ "$shell_crashes" -gt 0 ];then
  crash_verdict=fail;crash_message="detected $shell_crashes shell crash(es) in $shell_count selected suite(s)"
 fi
fi
printf 'result\tcrash-not-pass\t%s\tselected-observations\t%s\t%s\n' \
 "$crash_verdict" "$crash_message" 'inspect the bound test logs and correct the shell error' >> "$evidence_work/report"
verdict=pass;[ "$status" = 0 ] || verdict=fail
printf 'result\ttest-evidence-complete\t%s\tselected-observations\tprocess-status-and-bound-logs\t-\n' "$verdict" >> "$evidence_work/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$evidence_work/report")" >> "$evidence_work/report"
sh "$SELF/policy/format.sh" validate "$evidence_work/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$evidence_work/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
exit "$status"
