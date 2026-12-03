#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/compatibility-observation.sh -- each source role determines its own native architecture requirement; an unspecified target cannot become an implicit host/default architecture.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-target.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
printf 'one\tprogram\tfirst-{version}\tx86_64\ntwo\tprogram\tsecond-{version}\tuniversal\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="package" {$3="false"} {print}' "$w/context" > "$w/no-package"
mkdir "$w/dist"
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings;AR=$cl/bin/llvm-ar
export NM LIPO OTOOL STRINGS AR
printf 'extern int open(const char*,int,...); int main(void){open("%s/target-ran",1537,0600);return 99;}\n' "$w" > "$w/main.c"
printf 'extern int clock_gettime(int,void*); int main(void){return clock_gettime(0,0);}\n' > "$w/forbidden.c"
compile() {
 "$cl/bin/clang" --no-default-config -w -nostdlib -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-e,_main -Wl,-undefined,dynamic_lookup -Wl,-platform_version,macos,10.9,10.9 "$1" -o "$2"
}
compile "$w/main.c" "$w/dist/first-1.2-mavericks.1"
compile "$w/main.c" "$w/dist/second-1.2-mavericks.1"
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/no-package" --out "$w/plan"
conformance() {
 sh "$here/scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/$1" > "$w/out" 2> "$w/error" || { cat "$w/error";echo 'FAIL: real program conformance prerequisite';exit 1; }
 prerequisite=$w/$1
}
run() {
 mode=$1;name=$2;expected=$3;rc=0;shift 3
 sh "$here/scripts/policy/compatibility-observation.sh" "$mode" --root "$r" --plan "$w/plan" --dist "$w/dist" --artifact-evidence "$prerequisite" --evidence "$w/$name" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: compatibility $mode $name returned $rc expected $expected";cat "$w/out" "$w/error";exit 1; }
}
conformance target-conformance
run produce wrong-target 1
awk -F '\t' '$1=="observation" && $2=="one" && $3=="pass" {one=1} $1=="observation" && $2=="two" && $3=="fail" {two=1} END{exit !(one && two)}' "$w/wrong-target/native.tsv" || { echo 'FAIL: second source target not independently enforced';exit 1; }
awk -F '\t' '$1=="artifact" && $2=="two" && $4=="arm64 x86_64" {canonical=1} END{exit !canonical}' "$w/wrong-target/subjects.tsv" || { echo 'FAIL: universal target not canonicalized';exit 1; }
run verify wrong-target 1 --out "$w/wrong-target-verified"
printf 'one\tprogram\tfirst-{version}\tx86_64\ntwo\tprogram\tsecond-{version}\t-\n' > "$r/release-artifacts.tsv"
rm "$w/plan"
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/no-package" --out "$w/plan"
conformance unknown-target-conformance
run produce unknown-target 2
[ ! -e "$w/unknown-target" ] || { echo 'FAIL: unspecified target started compatibility evidence';exit 1; }
printf 'PASS: policy-compatibility-target\n'
