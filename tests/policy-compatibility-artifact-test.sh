#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/compatibility-observation.sh -- fresh complete source-planned raw programs, strict native analysis and bound readers/analyzer/references are required; conformance alone cannot prove forbidden imports absent.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
phase=${SHIPYARD_TEST_ANALYSIS_PHASE:-final}
case "$phase" in final|before-sign);;*)exit 2;;esac
phase_command() {
 if [ "$phase" = final ];then "$@";else "$@" --phase "$phase";fi
}
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-artifact.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
printf 'one\tprogram\tfirst-{version}\tx86_64\ntwo\tprogram\tsecond-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
if [ "$phase" = before-sign ];then
 printf 'feed\tfeed\twidget.xml\t-\nnotes\tnotes\tRELEASE_NOTES.md\t-\n' >> "$r/release-artifacts.tsv"
fi
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="package" {$3="false"} {print}' "$w/context" > "$w/no-package"
mkdir "$w/dist"
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$here/scripts/fetch_sdk.sh")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings;AR=$cl/bin/llvm-ar
export NM LIPO OTOOL STRINGS AR
printf 'extern int open(const char*,int,...); int main(void){open("%s/target-ran",1537,0600);return 99;}\n' "$w" > "$w/main.c"
printf 'extern int clock_gettime(int,void*); int main(void){return clock_gettime(0,0);}\n' > "$w/forbidden.c"
compile() {
 "$cl/bin/clang" --no-default-config -w -isysroot "$sdk" -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-undefined,dynamic_lookup -Wl,-platform_version,macos,10.9,10.9 "$1" -o "$2"
}
compile "$w/main.c" "$w/dist/first-1.2-mavericks.1"
compile "$w/main.c" "$w/dist/second-1.2-mavericks.1"
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/no-package" --out "$w/plan"
conformance() {
 phase_command sh "$here/scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/$1" > "$w/out" 2> "$w/error" || { cat "$w/error";echo 'FAIL: real program conformance prerequisite';exit 1; }
 prerequisite=$w/$1
}
run() {
 mode=$1;name=$2;expected=$3;rc=0;shift 3
 phase_command sh "$here/scripts/policy/compatibility-observation.sh" "$mode" --root "$r" --plan "$w/plan" --dist "$w/dist" --artifact-evidence "$prerequisite" --evidence "$w/$name" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: compatibility $mode $name returned $rc expected $expected";cat "$w/out" "$w/error";exit 1; }
}
conformance clean-conformance
saved_phase=$phase;phase=unknown
run produce unknown-phase 2
[ ! -e "$w/unknown-phase" ] || { echo 'FAIL: unknown phase created evidence';exit 1; }
phase=$saved_phase
run produce clean 0
run verify clean 0 --out "$w/clean-verified"
rule_id=raw-program-compatibility
[ "$phase" != before-sign ] || rule_id=$rule_id-before-sign
awk -F '\t' -v rule="$rule_id" '$1=="identity" && $2=="scope" && $3==rule "-observation" {scope=1} $1=="identity" && $2=="execution-authority" && $3=="none" {authority=1} $1=="result" && $2==rule && $3=="pass" {pass=1} END{exit !(scope && authority && pass)}' "$w/clean-verified" || { echo 'FAIL: raw observation scope/authority';exit 1; }
if [ "$phase" = before-sign ];then
 saved_phase=$phase;phase=final
 run verify clean 2 --out "$w/wrong-phase"
 [ ! -e "$w/wrong-phase" ] || { echo 'FAIL: unsigned analysis verified as final';exit 1; }
 phase=$saved_phase
fi
compile "$w/forbidden.c" "$w/dist/second-1.2-mavericks.1"
run verify clean 2 --out "$w/stale"
[ ! -e "$w/stale" ] || { echo 'FAIL: changed artifact retained proof';exit 1; }
conformance forbidden-conformance
run produce forbidden 1
run verify forbidden 1 --out "$w/forbidden-verified"
awk -F '\t' '$1=="observation" && $2=="one" && $3=="pass" {one=1} $1=="observation" && $2=="two" && $3=="fail" {two=1} END{exit !(one && two)}' "$w/forbidden/native.tsv" || { echo 'FAIL: second-only forbidden import omitted';exit 1; }
cp "$w/forbidden/native.tsv" "$w/native-saved"
awk '$1!="observation" || $2!="two"' "$w/native-saved" > "$w/forbidden/native.tsv"
run verify forbidden 2 --out "$w/dropped"
[ ! -e "$w/dropped" ] || { echo 'FAIL: dropped native observation published verification';exit 1; }
cp "$w/native-saved" "$w/forbidden/native.tsv"
printf '\n' >> "$prerequisite/producer.log"
run verify forbidden 2 --out "$w/changed-prerequisite"
[ ! -e "$w/changed-prerequisite" ] || { echo 'FAIL: changed prerequisite accepted';exit 1; }
# spec: scripts/policy/compatibility-observation.sh -- program reads never execute the supplied artifact.
[ ! -e "$w/target-ran" ] || { echo 'FAIL: target ran';exit 1; }
printf 'PASS: policy-compatibility-artifact\n'
