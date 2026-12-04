#!/bin/sh
# platform: host-agnostic
# spec: tests/test-evidence-test.sh -- run every selected observation, capture process status first, and publish only a complete bound result stream.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
evidence_scripts=$(CDPATH='' cd "$SELF/.." && pwd -P)
evidence_root=;evidence_plan=;evidence_dir=;evidence_artifacts=;evidence_dist=;evidence_ctest_json=;evidence_ctest_dir=;evidence_prepared=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --prepared)evidence_prepared=$2;;--root)evidence_root=$2;;--plan)evidence_plan=$2;;--evidence)evidence_dir=$2;;--artifacts)evidence_artifacts=$2;;--dist)evidence_dist=$2;;--ctest-json)evidence_ctest_json=$2;;--ctest-dir)evidence_ctest_dir=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$evidence_root" ] && [ -f "$evidence_plan" ] && [ -n "$evidence_dir" ] && [ ! -e "$evidence_dir" ] && [ ! -L "$evidence_dir" ] || exit 2
evidence_root=$(CDPATH='' cd "$evidence_root" && pwd -P)
. "$SELF/test-evidence-library.sh"
evidence_prepare_path || exit 2
case "$evidence_dir" in /*);;*)evidence_dir=$PWD/$evidence_dir;;esac
parent=$(CDPATH='' cd "$(dirname "$evidence_dir")" && pwd -P)
evidence_dir=$parent/$(basename "$evidence_dir")
case "$evidence_dir/" in "$evidence_root/"*)exit 2;;esac
evidence_work=$(mktemp -d "${TMPDIR:-/tmp}/test-execution.XXXXXX")
runner_finished=no
trap 'rc=$?;rm -rf "$evidence_work";if [ "$rc" = 0 ] && [ "$runner_finished" = no ];then exit 2;fi;exit "$rc"' EXIT
mkdir "$evidence_work/tmp"
cp "$evidence_plan" "$evidence_work/plan"
evidence_plan=$evidence_work/plan
evidence_context || exit 2
# spec: tests/test-evidence-test.sh -- an unsupported selection must not execute even an earlier supported observation.
awk -F '\t' '
 $1=="observation" && $3=="selected" {
  if($5!~/^(portable-files|artifact|prepared-source|native-target|plist-reader|macho-reader)(,(portable-files|artifact|prepared-source|native-target|plist-reader|macho-reader))*$/ ||
     $7!~/^(fixture|artifact|source):/ || ($2!~/^ctest:/ && $8!~/[.](sh|bats|bash)$/) ||
     ($2~/^ctest:/ && $5~/(^|,)(plist|macho)-reader(,|$)/))bad=1
  print
 }
 END{exit bad ? 2 : 0}
' "$evidence_plan" > "$evidence_work/selected" || { evidence_fail 'selected observation requires an unregistered execution adapter';exit 2; }
if [ -n "$evidence_ctest_json" ];then
 [ -d "$evidence_ctest_dir" ] && [ -f "$evidence_ctest_dir/CMakeCache.txt" ] || exit 2
 # spec: tests/test-evidence-ctest-deferred-test.sh -- native CTest JSON binds its declared directory spelling, including default working directories.
 case "$evidence_ctest_dir" in /*);;*)evidence_ctest_dir=$PWD/$evidence_ctest_dir;;esac
 cache_root=$(awk '/^CMAKE_HOME_DIRECTORY:INTERNAL=/ {n++;print substr($0,index($0,"=")+1)} END{if(n!=1)exit 2}' "$evidence_ctest_dir/CMakeCache.txt") || exit 2
 cache_root=$(CDPATH='' cd "$cache_root" && pwd -P) || exit 2
 [ "$cache_root" = "$evidence_root" ] || { evidence_fail 'configured CTest belongs to another source root';exit 2; }
 ctest_tool=$(command -v shipyard-ctest 2>/dev/null) || ctest_tool=$(command -v ctest) || exit 2
 case "$ctest_tool" in /*);;*)exit 2;;esac
 env -i PATH="$trusted_path" LC_ALL=C LANG=C TMPDIR="$evidence_work/tmp/" "$ctest_tool" --test-dir "$evidence_ctest_dir" --show-only=json-v1 > "$evidence_work/ctest-current.json" 2> "$evidence_work/ctest-discovery.error" || exit 2
 cmp -s "$evidence_ctest_json" "$evidence_work/ctest-current.json" || { evidence_fail 'configured CTest changed since planning';exit 2; }
fi
mkdir -m 700 "$evidence_dir"
mkdir "$evidence_dir/logs"
cp "$evidence_plan" "$evidence_dir/plan.tsv"
if [ -n "$evidence_artifacts" ];then cp "$evidence_artifacts" "$evidence_dir/artifact-bindings.tsv";evidence_artifacts=$evidence_dir/artifact-bindings.tsv;fi
if [ -n "$evidence_ctest_json" ];then cp "$evidence_ctest_json" "$evidence_dir/ctest.json";evidence_ctest_json=$evidence_dir/ctest.json;fi
evidence_dist_before=$evidence_dist_hash
printf 'schema\tshipyard-test-evidence/v1\n' > "$evidence_work/results"
awk -F '\t' '$1=="identity" {print}' "$evidence_plan" >> "$evidence_work/results"
printf 'identity\tplan-sha256\t%s\nidentity\texecution-authority\tnone\n' "$(evidence_hash "$evidence_plan")" >> "$evidence_work/results"
printf 'identity\tdist-tree-sha256\t%s\n' "$evidence_dist_before" >> "$evidence_work/results"
tab=$(printf '\t');i=0;status=0
while IFS="$tab" read -r record suite selected property capabilities owner input encoded_entry encoded_args entry_hash args_hash input_hash reason;do
 i=$((i+1));log=logs/$i.log
 entry=$(printf '%s' "$encoded_entry" | sh "$SELF/format.sh" decode) || exit 2
 case "$input" in
  source:*)observation_input=$evidence_prepared/${input#source:};;
  fixture:*)fixture=$(printf '%s' "${input#fixture:}" | sh "$SELF/format.sh" decode) || exit 2;observation_input=$evidence_root/$fixture;;
  artifact:*)encoded_path=$(awk -F '\t' -v role="${input#artifact:}" '$1==role {print $3}' "$evidence_work/artifact-facts");observation_input=$(printf '%s' "$encoded_path" | sh "$SELF/format.sh" decode) || exit 2;;
  *)exit 2;;
 esac
 case "$suite" in ctest:*)ordinal=${suite#ctest:};ordinal=${ordinal%%:*};test_number=$((ordinal+1));set -- "$ctest_tool" --test-dir "$evidence_ctest_dir" --tests-information "$test_number,$test_number" --verbose --no-tests=error;;*)
 case "$entry" in *.bats)set -- bats --tap "$entry";;*.bash)set -- bash "$entry";;*)set -- sh "$entry";;esac;;esac
 if [ "$encoded_args" != - ];then
  args=$(printf '%s' "$encoded_args" | sh "$SELF/format.sh" decode) || exit 2
  argument=
  while IFS= read -r argument || [ -n "$argument" ];do
   decoded=$(printf '%s' "$argument" | sh "$SELF/format.sh" decode) || exit 2
   set -- "$@" "$decoded"
  done < "$evidence_root/$args"
 fi
 case ",$capabilities," in
  *,plist-reader,*)
   evidence_reader_context plist || exit 2
   set -- "STEVEDORE=$evidence_reader_tool_a" "$@";;
 esac
 case ",$capabilities," in
  *,macho-reader,*)
   evidence_reader_context macho || exit 2
   set -- "LIPO=$evidence_reader_tool_a" "OTOOL=$evidence_reader_tool_b" "$@";;
 esac
 rc=0
 (cd "$evidence_root" && env -i PATH="$trusted_path" LC_ALL=C LANG=C TZ=UTC TMPDIR="$evidence_work/tmp/" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 SHIPYARD_SCRIPTS="$evidence_scripts" SHIPYARD_TEST_INPUT="$observation_input" "$@") > "$evidence_dir/$log" 2>&1 < /dev/null || rc=$?
 # spec: tests/test-evidence-test.sh -- success text cannot replace the just-completed producer status.
 case "$suite" in
  ctest:*)result=$(evidence_classify_ctest "$suite" "$rc" "$evidence_dir/$log") || exit 2;;
  *)result=$(sh "$evidence_scripts/run-repo-tests.sh" --classify "$entry" "$rc" "$evidence_dir/$log") || exit 2;;
 esac
 case "$result" in pass);;fail)status=1;;*)exit 2;;esac
 printf 'observation\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$suite" "$result" "$rc" "$entry_hash" "$args_hash" "$input_hash" "$(evidence_hash "$evidence_dir/$log")" "$log" >> "$evidence_work/results"
done < "$evidence_work/selected"
if [ -n "$evidence_ctest_json" ];then
 env -i PATH="$trusted_path" LC_ALL=C LANG=C TMPDIR="$evidence_work/tmp/" "$ctest_tool" --test-dir "$evidence_ctest_dir" --show-only=json-v1 > "$evidence_work/ctest-after.json" 2> "$evidence_work/ctest-discovery.error" || exit 2
 cmp -s "$evidence_ctest_json" "$evidence_work/ctest-after.json" || { evidence_fail 'configured CTest changed during execution';exit 2; }
fi
evidence_context || exit 2
[ "$evidence_dist_before" = "$evidence_dist_hash" ] || { evidence_fail 'dist changed during observation';exit 2; }
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$evidence_work/results")" >> "$evidence_work/results"
cp "$evidence_work/results" "$evidence_dir/results.tsv.pending"
ln "$evidence_dir/results.tsv.pending" "$evidence_dir/results.tsv" || exit 2
rm "$evidence_dir/results.tsv.pending"
evidence_records || exit 2
runner_finished=yes
exit "$status"
