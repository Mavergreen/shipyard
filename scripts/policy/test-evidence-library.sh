# platform: host-agnostic
# spec: tests/test-evidence-test.sh -- producer and consumer use the same fresh plan/context authority; saved success text is not a process result.
evidence_fail() { printf 'test-evidence: %s\n' "$1" >&2;return 2; }
# spec: tests/test-evidence-path-test.sh -- filter the candidate from host tools before metadata lookups can receive caller credentials.
evidence_prepare_path() {
 trusted_path=;evidence_path_ifs=$IFS;IFS=:
 for directory in $PATH;do
  case "$directory" in /*);;*)continue;;esac
  directory=$(CDPATH='' cd "$directory" 2>/dev/null && pwd -P) || continue
  evidence_owned=no
  for evidence_boundary in "$evidence_root" "$@";do
   [ -n "$evidence_boundary" ] || continue
   case "$directory/" in "${evidence_boundary%/}/"*)evidence_owned=yes;;esac
  done
  [ "$evidence_owned" = no ] || continue
  trusted_path=${trusted_path:+$trusted_path:}$directory
 done
 IFS=$evidence_path_ifs
 [ -n "$trusted_path" ] || return 2
 PATH=$trusted_path;export PATH
}
evidence_hash() {
 shasum -a 256 < "$1" > "$evidence_work/hash" || return 2
 read -r evidence_digest evidence_rest < "$evidence_work/hash" || return 2
 [ "${#evidence_digest}" = 64 ] || return 2
 case "$evidence_digest" in *[!a-f0-9]*)return 2;;esac
 printf '%s\n' "$evidence_digest"
}
evidence_plan_identity() { awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$evidence_plan"; }
# spec: tests/test-evidence-plist-reader-test.sh and tests/test-evidence-macho-reader-test.sh -- recheck bound host readers outside the candidate inputs before consumption.
evidence_reader_context() {
 evidence_reader_tool_a=;evidence_reader_tool_b=
 expected_reader=$(evidence_plan_identity "$1-reader-sha256") || return 2
 [ -n "$expected_reader" ] || return 0
 /bin/sh "$evidence_scripts/policy/test-reader-binding.sh" "$1" "$evidence_root" \
  "$evidence_dist" "$evidence_prepared" "$evidence_dir" > "$evidence_work/reader" ||
  { evidence_fail "the bound $1 reader is unavailable";return 2; }
 IFS="$(printf '\t')" read -r actual_reader encoded_reader_a encoded_reader_b < "$evidence_work/reader" || return 2
 [ "$actual_reader" = "$expected_reader" ] ||
  { evidence_fail "the $1 reader changed since planning";return 2; }
 evidence_reader_tool_a=$(printf '%s' "$encoded_reader_a" | sh "$evidence_scripts/policy/format.sh" decode) || return 2
 case "$evidence_reader_tool_a" in /*);;*)return 2;;esac
 if [ "$1" = macho ];then
  evidence_reader_tool_b=$(printf '%s' "$encoded_reader_b" | sh "$evidence_scripts/policy/format.sh" decode) || return 2
  case "$evidence_reader_tool_b" in /*);;*)return 2;;esac
 else [ -z "$encoded_reader_b" ] || return 2;fi
}
evidence_context() {
 sh "$evidence_scripts/policy/test-plan-format.sh" "$evidence_plan" || return 2
 [ "$(evidence_plan_identity policy-code-sha256)" = "$(sh "$evidence_scripts/policy/code-digest.sh")" ] && [ "$(evidence_plan_identity helper-tree-sha256)" = "$(sh "$evidence_scripts/policy/helper-digest.sh")" ] || { evidence_fail 'test selection belongs to another trusted implementation';return 2; }
 evidence_tier=$(evidence_plan_identity tier)
 case "$evidence_tier" in checkout|source|artifact|runtime);;*)evidence_fail 'this tier requires a registered execution adapter';return 2;;esac
 prepared_identity=$(evidence_plan_identity prepared-manifest-sha256)
 if [ "$prepared_identity" != - ];then
  [ -n "$evidence_prepared" ] && [ -d "$evidence_prepared" ] && [ ! -L "$evidence_prepared" ] && [ -f "$evidence_prepared/.shipyard-sources.tsv" ] && [ ! -L "$evidence_prepared/.shipyard-sources.tsv" ] || return 2
  evidence_prepared=$(CDPATH='' cd "$evidence_prepared" && pwd -P) || return 2
  [ "$(evidence_hash "$evidence_prepared/.shipyard-sources.tsv")" = "$prepared_identity" ] || return 2
 elif [ -n "$evidence_prepared" ];then evidence_fail 'prepared input was not selected by this plan';return 2;fi
 evidence_os=$(uname -s);evidence_arch=$(uname -m)
 case "$evidence_arch" in aarch64)evidence_arch=arm64;;esac
 evidence_host=$evidence_os/$evidence_arch
 [ "$evidence_host" = "$(evidence_plan_identity host)" ] || { evidence_fail 'plan requires a different execution host';return 2; }
 evidence_source=$evidence_work/current-source
 rm -f "$evidence_source" "$evidence_work/replanned"
 sh "$evidence_scripts/policy/snapshot.sh" --root "$evidence_root" --out "$evidence_source" || return 2
 [ "$(evidence_hash "$evidence_source")" = "$(evidence_plan_identity source-snapshot-sha256)" ] || { evidence_fail 'source or suite inputs changed since planning';return 2; }
 evidence_dist_hash=-
 artifact_identity=$(evidence_plan_identity artifact-bindings-sha256)
 if [ "$artifact_identity" != - ];then
  [ -n "$evidence_artifacts" ] && [ -f "$evidence_artifacts" ] && [ ! -L "$evidence_artifacts" ] && [ -d "$evidence_dist" ] || return 2
  [ "$(evidence_hash "$evidence_artifacts")" = "$artifact_identity" ] || return 2
  evidence_dist=$(CDPATH='' cd "$evidence_dist" && pwd -P) || return 2
  sh "$evidence_scripts/policy/regular-output-tree.sh" "$evidence_dist" || return 2
  rm -f "$evidence_work/artifact-facts" "$evidence_work/dist-snapshot"
  sh "$evidence_scripts/policy/artifact-bindings.sh" "$evidence_artifacts" "$(evidence_plan_identity source-snapshot-sha256)" "$evidence_work/artifact-facts" || return 2
  # spec: tests/test-evidence-artifact-test.sh -- artifact roles come from source-bound observations, rather than a producer-selected inventory.
  awk -F '\t' 'FILENAME==ARGV[1] {if($1=="observation" && $7~/^artifact:/)expected[substr($7,10)]=1;next} {if(!($1 in expected))bad=1;seen[$1]=1} END{for(k in expected)if(!seen[k])bad=1;exit bad ? 2 : 0}' "$evidence_plan" "$evidence_work/artifact-facts" || return 2
  : > "$evidence_work/dist-paths"
  evidence_tab=$(printf '\t')
  while IFS="$evidence_tab" read -r role digest encoded_path;do
   artifact_path=$(printf '%s' "$encoded_path" | sh "$evidence_scripts/policy/format.sh" decode) || return 2
   artifact_parent=$(CDPATH='' cd "$(dirname "$artifact_path")" && pwd -P) || return 2
   artifact_physical=$artifact_parent/$(basename "$artifact_path")
   case "$artifact_physical" in "$evidence_dist"/*);;*)evidence_fail 'artifact binding escapes the supplied dist';return 2;;esac
   printf '%s' "${artifact_physical#"$evidence_dist"/}" | sh "$evidence_scripts/policy/format.sh" encode >> "$evidence_work/dist-paths" || return 2
   printf '\n' >> "$evidence_work/dist-paths"
  done < "$evidence_work/artifact-facts"
  sh "$evidence_scripts/policy/snapshot.sh" --tree --root "$evidence_dist" --out "$evidence_work/dist-snapshot" || return 2
  awk -F '\t' 'FILENAME==ARGV[1] {expected[$0]=1;next} $1=="subject" {if($3!="file" || !($2 in expected))bad=1;seen[$2]=1;n++} END{for(k in expected)if(!seen[k])bad=1;exit (bad || !n) ? 2 : 0}' "$evidence_work/dist-paths" "$evidence_work/dist-snapshot" || return 2
  evidence_dist_hash=$(evidence_hash "$evidence_work/dist-snapshot") || return 2
 elif [ -n "$evidence_artifacts" ];then evidence_fail 'artifact context was not selected by this plan';return 2
 fi
 ctest_identity=$(evidence_plan_identity ctest-json-sha256)
 if [ "$ctest_identity" != - ];then
  [ -n "$evidence_ctest_json" ] && [ -f "$evidence_ctest_json" ] && [ ! -L "$evidence_ctest_json" ] || return 2
  [ "$(evidence_hash "$evidence_ctest_json")" = "$ctest_identity" ] || return 2
  rm -rf "$evidence_work/ctest-inputs"
  sh "$evidence_scripts/policy/ctest-inputs.sh" "$evidence_ctest_json" "$evidence_work/ctest-inputs" || return 2
  [ "$(evidence_hash "$evidence_work/ctest-inputs/executables")" = "$(evidence_plan_identity ctest-executables-sha256)" ] || return 2
  # spec: tests/test-evidence-ctest-test.sh -- suite arguments cannot override the controller's test selection.
  awk -F '\t' '$1=="observation" && $3=="selected" && $2~/^ctest:/ && $9!="-" {bad=1} END{exit bad ? 2 : 0}' "$evidence_plan" || { evidence_fail 'CTest argument files require a registered test-argument adapter';return 2; }
  awk -F '\t' '$1=="observation" && $3=="selected" && $2~/^ctest:/ {print $2}' "$evidence_plan" > "$evidence_work/ctest-suites"
  while IFS= read -r suite;do
   sh "$evidence_scripts/policy/ctest-contract.sh" "$evidence_work/ctest-inputs/model" "$suite" > "$evidence_work/ctest-contract" || return 2
  done < "$evidence_work/ctest-suites"
 elif [ -n "$evidence_ctest_json" ];then return 2;fi
 evidence_reader_context plist && evidence_reader_context macho || return 2
 set -- sh "$evidence_scripts/test-plan.sh" --root "$evidence_root" --snapshot "$evidence_source" --tier "$evidence_tier" --host "$evidence_host" --out "$evidence_work/replanned"
 [ -z "$evidence_prepared" ] || set -- "$@" --prepared "$evidence_prepared"
 [ -z "$evidence_artifacts" ] || set -- "$@" --artifacts "$evidence_artifacts"
 [ -z "$evidence_ctest_json" ] || set -- "$@" --ctest-json "$evidence_ctest_json"
 "$@" || return 2
 cmp -s "$evidence_plan" "$evidence_work/replanned" || { evidence_fail 'plan differs from current complete test selection';return 2; }
 awk -F '\t' '$1=="summary" {if($2<1 || $4!=0 || $5!=0)bad=1;summary++} END{exit bad || summary!=1}' "$evidence_plan" || { evidence_fail 'plan has no complete executable selection';return 2; }
}
evidence_records() {
 [ -f "$evidence_dir/results.tsv" ] && [ ! -L "$evidence_dir/results.tsv" ] || return 2
 tr -d '\000' < "$evidence_dir/results.tsv" > "$evidence_work/no-nul" || return 2
 cmp -s "$evidence_dir/results.tsv" "$evidence_work/no-nul" || return 2
 evidence_plan_hash=$(evidence_hash "$evidence_plan") || return 2
 awk -F '\t' -v expected_plan="$evidence_plan_hash" -v expected_dist="$evidence_dist_hash" '
  function hash(s) {return length(s)==64 && s!~/[^a-f0-9]/}
  FILENAME==ARGV[1] {
   if($1=="identity")expected[$2]=$3
   if($1=="observation" && $3=="selected") {entry[$2]=$10;args[$2]=$11;input[$2]=$12;planned++}
   next
  }
  FNR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-test-evidence/v1")bad=1;next}
  {
   if(done)bad=1
   if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n)bad=1;done=1;next};n++
   if($1=="identity") {
    if(NF!=3 || ids[$2]++)bad=1
    if($2=="plan-sha256") {if($3!=expected_plan)bad=1}
    else if($2=="execution-authority") {if($3!="none")bad=1}
    else if($2=="dist-tree-sha256") {if($3!=expected_dist)bad=1}
    else if(!($2 in expected) || $3!=expected[$2])bad=1
   } else if($1=="observation") {
    if(NF!=9 || !($2 in entry) || seen[$2]++ || $3!~/^(pass|fail)$/ || $4!~/^(0|[1-9][0-9]*)$/ || $4+0>255 || $5!=entry[$2] || $6!=args[$2] || $7!=input[$2] || !hash($8) || $9!~/^logs\/[0-9]+[.]log$/ || logs[$9]++)bad=1
    observed++
   } else bad=1
  }
  END {for(k in expected)if(ids[k]!=1)bad=1;if(!done || ids["plan-sha256"]!=1 || ids["execution-authority"]!=1 || ids["dist-tree-sha256"]!=1 || observed!=planned || !observed)bad=1;exit bad ? 2 : 0}
 ' "$evidence_plan" "$evidence_dir/results.tsv" || return 2
}

evidence_classify_ctest() {
 suite=$1;raw_status=$2;controller_log=$3
 ordinal=${suite#ctest:};ordinal=${ordinal%%:*}
 index_number=$((ordinal+1))
 sh "$evidence_scripts/policy/ctest-contract.sh" "$evidence_work/ctest-inputs/model" "$suite" > "$evidence_work/ctest-contract" || return 2
 evidence_tab=$(printf '\t')
 IFS="$evidence_tab" read -r encoded_entry will_fail < "$evidence_work/ctest-contract" || return 2
 entry=$(printf '%s' "$encoded_entry" | sh "$evidence_scripts/policy/format.sh" decode) || return 2
 : > "$evidence_work/ctest-child.log"
 result=$(CTEST_CHILD_LOG="$evidence_work/ctest-child.log" awk -v index_number="$index_number" -v process_status="$raw_status" -f "$evidence_scripts/policy/ctest-result.awk" "$controller_log") || return 2
 if [ "$result" = fail ];then printf 'fail\n';return 0;fi
 sh "$evidence_scripts/run-repo-tests.sh" --classify "$entry" 0 "$evidence_work/ctest-child.log"
}
