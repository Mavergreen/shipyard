#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/compatibility-result.sh -- independently consume real complete strict native results without opening their recorded artifact/context paths.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-result.XXXXXX");trap 'rm -rf "$w"' EXIT
unset MAVERGREEN_OBJC_STRICT MAVERGREEN_OBJC_ROOT MAVERGREEN_OBJC_REFERENCES MAVERGREEN_OBJC_BUILD_EVIDENCE MAVERGREEN_OBJC_PROVIDER_PREFIX MAVERGREEN_OBJC_SOURCE_RECEIPT MAVERGREEN_OBJC_SOURCE_ROOT MAVERGREEN_OBJC_CRATE_SOURCES MAVERGREEN_OBJC_SDK_ROOT MAVERGREEN_OBJC_LINK_MAP MAVERGREEN_OBJC_OBJECT_DIRS MAVERGREEN_OBJC_DSYM MAVERGREEN_OBJC_ROOT_KIND MAVERGREEN_OBJC_REPORT_DIR OBJC_COMPAT MAVERICKS_ALLOW_SELECTORS MAVERICKS_POST_10_9_SELECTORS MAVERICKS_ALLOW_ARCHS MAVERGREEN_DRYDOCK_PREFIX
mkdir "$w/root" "$w/repo"
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
refs=$(sh "$here/scripts/objc-reference-dir.sh")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings
export NM LIPO OTOOL STRINGS
printf 'int main(void){return 99;}\n' > "$w/main.c"
compile() {
 "$cl/bin/clang" --no-default-config -w -nostdlib -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target "$1" -Wl,-e,_main "-Wl,-platform_version,macos,$2,$3" "$w/main.c" -o "$w/root/$4"
}
compile x86_64-apple-macos10.9 10.9 10.9 first
compile x86_64-apple-macos10.9 10.9 10.9 second
for artifact in first second;do
 arch=x86_64
 MAVERICKS_DEVIATIONS_ROOT="$w/repo" MAVERGREEN_OBJC_STRICT=1 MAVERICKS_ALLOW_ARCHS="$arch" MAVERGREEN_OBJC_ROOT="$w/root" MAVERGREEN_OBJC_REFERENCES="$refs" sh "$here/scripts/assert_binary_compatible.sh" "$w/root/$artifact" > "$w/baseline" 2>&1 || { cat "$w/baseline";echo 'FAIL: genuine single-artifact strict prerequisite';exit 1; }
done
frame() {
 name=$1;selection=$2;context=$3
 printf 'schema\tshipyard-compatibility-inputs/v1\n' > "$w/$name"
 n=0
 for artifact in first second;do
  [ "$artifact" != second ] || [ "$selection" != first ] || continue
  case "$artifact" in first)arch=x86_64;;second)arch=$second_arch;;esac
  printf 'artifact\t%s\t%s\t%s\t%s\ncontext\t%s\treferences\t%s\n' "$artifact" "$w/root/$artifact" "$arch" "$w/root" "$artifact" "$refs" >> "$w/$name"
  n=$((n+2))
 done
 if [ "$context" = missing-provider ];then printf 'context\tsecond\tprovider-prefix\t%s\n' "$w/missing-provider" >> "$w/$name";n=$((n+1));fi
 printf 'end\t%s\n' "$n" >> "$w/$name"
}
run_count=0
run() {
 name=$1;expected=$2;rc=0;run_count=$((run_count+1));last_observations=$w/$name-$run_count.observations
 MAVERICKS_DEVIATIONS_ROOT="$w/repo" sh "$here/scripts/assert_binary_compatible.sh" --subjects "$w/$name" --observations "$last_observations" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: compatibility batch $name returned $rc expected $expected";cat "$w/out" "$w/error";exit 1; }
 case "$expected" in 2|4)[ ! -e "$last_observations" ] || { echo 'FAIL: incomplete batch published observations';exit 1; };;esac
}
facts() {
 sh "$here/scripts/deviations.sh" "$w/repo" > "$w/declarations-raw"
 . "$here/scripts/deviation-reason.sh"
 shipyard_deviation_facts < "$w/declarations-raw" > "$w/facts"
}
consume() {
 name=$1;frame_input=$2;facts_input=$3;observations_input=$4;status_input=$5;expected=$6;rc=0
 sh "$here/scripts/policy/compatibility-result.sh" "$frame_input" "$facts_input" "$observations_input" "$status_input" > "$w/consumer.out" 2> "$w/consumer.err" || rc=$?
 [ "$rc" = "$expected" ] && [ ! -s "$w/consumer.out" ] || { echo "FAIL: consumer $name returned $rc expected $expected";cat "$w/consumer.err";exit 1; }
}
second_arch=x86_64
frame genuine complete none
run genuine 0
passing=$last_observations
facts
consume genuine "$w/genuine" "$w/facts" "$passing" 0 0
consume status-conflict "$w/genuine" "$w/facts" "$passing" 1 2
for status in 2 4 77;do consume incomplete "$w/genuine" "$w/facts" "$passing" "$status" 2;done
second_arch=arm64
frame wrong-arch complete none
run wrong-arch 1
consume failed "$w/wrong-arch" "$w/facts" "$last_observations" 1 1
consume false-success "$w/wrong-arch" "$w/facts" "$last_observations" 0 2
second_arch=x86_64
printf '# Ingredients\n\n## Conformance deviations\n\n- sdk-pin:*/second: actual second fixture\n' > "$w/repo/INGREDIENTS.md"
frame unused first none
run unused 1
facts
unused=$last_observations
consume unused "$w/unused" "$w/facts" "$unused" 1 1
compile x86_64-apple-macos10.9 10.10 10.9 second
run genuine 0
scoped=$last_observations
consume used-only-second "$w/genuine" "$w/facts" "$scoped" 0 0
cp "$w/facts" "$w/scoped-facts"
: > "$w/empty-facts"
consume changed-source "$w/genuine" "$w/empty-facts" "$scoped" 0 2
# spec: scripts/policy/compatibility-result.sh -- these are mutations of real native reports, never a fabricated successful analyzer.
for mutation in dropped duplicate unknown count measured excused authority declarations summary trailing nul truncated;do
 case "$mutation" in
  dropped)awk '$1!="observation" || $2!="second"' "$scoped" > "$w/mutant";;
  duplicate)awk -F '\t' 'BEGIN{OFS="\t"} $1=="observation" {$2="first"} {print}' "$scoped" > "$w/mutant";;
  unknown)awk -F '\t' 'BEGIN{OFS="\t"} $1=="observation" {$2="unknown"} {print}' "$scoped" > "$w/mutant";;
  count)awk -F '\t' 'BEGIN{OFS="\t"} $1=="end" {$2=999} {print}' "$scoped" > "$w/mutant";;
  measured|excused)case "$mutation" in measured)column=5;;*)column=4;;esac;awk -F '\t' -v column="$column" 'BEGIN{OFS="\t"} $1=="observation" {$column=2} {print}' "$scoped" > "$w/mutant";;
  authority)awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="execution-authority" {$3="publish"} {print}'  "$scoped" > "$w/mutant";;
  declarations)awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="declarations-sha256" {$3="0000"} {print}' "$scoped" > "$w/mutant";;
  summary)awk -F '\t' 'BEGIN{OFS="\t"} $1=="summary" {$4=1} {print}' "$scoped" > "$w/mutant";;
  trailing)cat "$scoped" > "$w/mutant";printf 'identity\tunknown\tvalue\n' >> "$w/mutant";;
  nul)cat "$scoped" > "$w/mutant";printf '\000' >> "$w/mutant";;
  truncated)sed '$d' "$scoped" > "$w/mutant";;
 esac
 consume "$mutation" "$w/genuine" "$w/facts" "$w/mutant" 0 2
done
for mutation in ordinal type duplicate;do
 case "$mutation" in
  ordinal)awk -F '\t' 'BEGIN{OFS="\t"} $1=="unused" {$3=999} {print}' "$unused" > "$w/mutant";;
  type)awk -F '\t' 'BEGIN{OFS="\t"} $1=="unused" {$2="objc-api"} {print}' "$unused" > "$w/mutant";;
  duplicate)awk '$1=="unused" {print} {print}' "$unused" > "$w/mutant";;
 esac
 consume "unused-$mutation" "$w/unused" "$w/facts" "$w/mutant" 1 2
done
cat "$w/genuine" > "$w/changed-frame";printf '\n' >> "$w/changed-frame"
consume changed-frame "$w/changed-frame" "$w/facts" "$scoped" 0 2
rm -rf "$w/root"
consume recorded-paths-are-data "$w/genuine" "$w/scoped-facts" "$scoped" 0 0
printf 'PASS: policy-compatibility-result\n'
