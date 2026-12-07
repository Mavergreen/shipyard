#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-tests-discovered-test.sh -- compare tracked suites with reachable, bound workflow discovery routes.
set -eu
LC_ALL=C;export LC_ALL
[ "${1-}" = tests-discovered ] || exit 2
shift
root=;snapshot=;kind=auto
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -r "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/freeze-source-set.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-test-discovery.XXXXXX");trap 'rm -rf "$w"' EXIT
tab=$(printf '\t')
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'schema\tshipyard-policy/v1\nresult\ttests-discovered\t%s\t%s\t%s\t%s\nend\t1\n' \
  "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")"
}
case "$kind" in
 auto|non-product)result not-applicable . 'no declared product checkout context' -;exit 0;;
 product);;*)exit 2;;
esac
has_subject() {
 awk -F '\t' -v name="$1" '$1=="subject" && $2==name && $7=="tracked" {found=1} END{exit !found}' "$snapshot"
}
if ! has_subject .github/workflows/release.yml && ! has_subject .github/workflows/release.yaml &&
   ! has_subject MavericksShipyardConfig.cmake;then
 result not-applicable . 'no canonical product workflow is tracked' -
 exit 0
fi
blocked() {
 result blocked .github/workflows "$1" 'restore supported workflow evidence and whole-suite discovery'
 exit 0
}
sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored" || blocked 'tracked test and workflow ownership could not be established'
awk -F '\t' '$1=="subject" && $7=="tracked" && $2~/^tests\/[^\/]+[.](sh|bats)$/ && $3=="file" {print $2}' "$w/authored" > "$w/shell-tests"
if awk -F '\t' '$1=="subject" && $7=="tracked" && $2~/^tests\/[^\/]+[.](sh|bats)$/ && $3!="file" {found=1} END{exit !found}' "$w/authored";then
 blocked 'a tracked top-level test is not a regular authored file'
fi
awk -F '\t' '$1=="subject" && $7=="tracked" {
 if($2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/)print "workflow\t" $2 "\t" $5
 else if($2=="CMakeLists.txt" || $2=="CMakePresets.json")print "cmake\t" $2 "\t" $5
 else if($2=="scripts/run-repo-tests.sh" || $2==".github/actions/install/action.yml" ||
         $2=="scripts/policy/shipyard-install-environment.sh")print "local-runner\t" $2 "\t" $5
}' "$w/authored" > "$w/subjects"
mode=ctest
if [ -s "$w/shell-tests" ];then mode=shell;fi
if [ "$mode" = ctest ] && ! has_subject CMakeLists.txt;then
 result not-applicable . 'no tracked top-level shell suites or CTest driver' -
 exit 0
fi
policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" ||
 blocked 'workflow or CMake source changed or cannot be frozen'
native_runner=0;local_install=0
if cmp -s "$w/staged/scripts/run-repo-tests.sh" "$SELF/../run-repo-tests.sh";then
 native_runner=1
 if cmp -s "$w/staged/.github/actions/install/action.yml" "$SELF/../../.github/actions/install/action.yml" &&
    cmp -s "$w/staged/scripts/policy/shipyard-install-environment.sh" "$SELF/shipyard-install-environment.sh";then
  local_install=1
 fi
fi
: > "$w/whole-presets"
if [ "$mode" = ctest ];then
 awk -v test_discovery=1 -f "$SELF/cmake-packager.awk" "$w/staged/CMakeLists.txt" > "$w/ctest" ||
  blocked 'the tracked CMake test declaration could not be inspected'
 if [ ! -s "$w/ctest" ];then
  result not-applicable . 'no tracked top-level shell suites or CTest declaration observed' -
  exit 0
 fi
 if [ -f "$w/staged/CMakePresets.json" ];then
  sh "$SELF/structured/read.sh" read-json "$w/staged/CMakePresets.json" --out "$w/preset-model" &&
  sh "$SELF/structured/bind-source.sh" "$w/preset-model" "$w/staged/CMakePresets.json" json ||
   blocked 'the tracked CTest presets could not be inspected'
  awk -F '\t' '
   $1~/^(map|list|scalar)$/ {kind[$2]=$1;type[$2]=$3;value[$2]=$4}
   $2~/^[$]\/testPresets\/[0-9]+\/name$/ {
    path=$2;sub(/\/name$/,"",path);presets[path]=$4;uses[$4]++
   }
   END {
    for(path in presets)if(uses[presets[path]]==1 && type[path "/name"]=="string" &&
      type[path "/configurePreset"]=="string" && value[path "/configurePreset"]!="" &&
      !((path "/filter") in kind) && !((path "/inherits") in kind) && !((path "/condition") in kind))
     print presets[path]
   }
  ' "$w/preset-model" > "$w/whole-presets"
 fi
fi
: > "$w/graph"
entry() {
 for event in pull_request push workflow_dispatch;do
  ref=refs/heads/main;[ "$event" != pull_request ] || ref=refs/pull/1/merge
  rc=0
  sh "$SELF/workflow/model.sh" applicable --model "$w/model" --event "$event" --ref "$ref" --base-ref refs/heads/main > "$w/apply" || rc=$?
  if [ "$rc" = 0 ] && grep -q "^applicable${tab}yes${tab}" "$w/apply";then
   printf 'entry\t%s\n' "$encoded" >> "$w/graph";return
  fi
  if [ "$rc" != 0 ];then printf 'uncertain-entry\t%s\n' "$encoded" >> "$w/graph";fi
 done
}
while IFS="$tab" read -r source_kind encoded digest;do
 [ "$source_kind" = workflow ] || continue
 file=$(policy_decode_path "$encoded") || blocked 'a workflow path could not be decoded'
 rm -f "$w/model"
 sh "$SELF/workflow/model.sh" read "$w/staged/$file" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$w/staged/$file" yaml ||
  blocked 'a tracked workflow could not be modeled'
 SHIPYARD_LOCAL_INSTALL=$local_install awk -f "$SELF/structured/json-library.awk" -f "$SELF/workflow/expressions.awk" \
  -f "$SELF/workflow/script-location-model.awk" "$w/model" > "$w/locations" ||
  blocked 'workflow checkout and install bindings could not be inspected'
 awk -v graph=1 -v test_kind="$mode" -v native_runner="$native_runner" \
  -v locations="$w/locations" -v presets="$w/whole-presets" \
  -f "$SELF/workflow/test-discovery.awk" "$w/model" > "$w/facts" ||
  blocked 'workflow suite commands could not be inspected'
 awk -F '\t' -v file="$encoded" 'BEGIN{OFS="\t"} {print $1,file,$2,$3}' "$w/facts" >> "$w/graph"
 entry
done < "$w/subjects"
awk -F '\t' -v suite="$mode" '
 $1=="entry" {reachable[$2]=1}
 $1=="uncertain-entry" {uncertain=1}
 $1=="callable" {callable[$2]=1}
 $1=="call" {caller[++calls]=$2;callee[calls]=$3}
 $1=="route" && $4==suite {path[++routes]=$2;step[routes]=$3}
 $1=="uncertain" {unknown[$2]=1}
 END {
  do {
   changes=0
   for(i=1;i<=calls;i++)if(reachable[caller[i]] && !reachable[callee[i]]) {
    if(callable[callee[i]]){reachable[callee[i]]=1;changes++}
    else uncertain=1
   }
  } while(changes)
  for(i=1;i<=routes;i++)if(reachable[path[i]]) {print path[i] ":" step[i];exit}
  for(file in unknown)if(reachable[file])uncertain=1
  if(uncertain)print "blocked"
 }' "$w/graph" > "$w/verdict"
snapshot_mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$snapshot_mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
sh "$SELF/snapshot.sh" "$@" && cmp -s "$snapshot" "$w/current" ||
 blocked 'source changed during workflow discovery inspection'
case "$(cat "$w/verdict")" in
 '')result fail .github/workflows "no reachable workflow invokes whole-suite $mode discovery" 'run the shared shell runner or the full configured CTest suite';;
 blocked)blocked 'a reachable workflow or trigger needs additional suite route evidence';;
 *)route=$(cat "$w/verdict");result pass "$route" "reachable workflow invokes whole-suite $mode discovery" -;;
esac
