#!/bin/sh
# platform: host-agnostic
# spec: scripts/artifact-facts.sh and scripts/policy/artifact-observation.sh -- source-declared raw Mach-O programs use the existing readers and conformance judgement, without being mistaken for unmeasured data files.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-program.XXXXXX")
trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
printf 'program\tprogram\twidget-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="package" {$3="false"} {print}' "$w/context" > "$w/no-package"
mkdir "$w/dist"
printf '#include <stdio.h>\nint main(void){FILE *f=fopen("%s/target-ran","w");if(f){fputs("executed",f);fclose(f);}return 99;}\n' "$w" > "$w/main.c"
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$here/scripts/fetch_sdk.sh")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings
export NM LIPO OTOOL STRINGS
for floor in 10.9 10.10;do
 expected=0;[ "$floor" = 10.9 ] || expected=1
 "$cl/bin/clang" --no-default-config -w -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -isysroot "$sdk" "-Wl,-platform_version,macos,$floor,10.9" "$w/main.c" -o "$w/dist/widget-1.2-mavericks.1"
 sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/no-package" --out "$w/$floor.plan"
 rc=0
 sh "$here/scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/$floor.plan" --dist "$w/dist" --evidence "$w/$floor.evidence" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: raw program floor $floor returned $rc expected $expected";cat "$w/error";if [ -f "$w/$floor.evidence/consumer.log" ];then cat "$w/$floor.evidence/consumer.log";fi;if [ -f "$w/$floor.evidence/observation.tsv" ];then cat "$w/$floor.evidence/observation.tsv";fi;exit 1; }
 awk '$1=="macho" && $2=="widget-1.2-mavericks.1" && $3==$2 && $4=="x86_64" {n++} END{exit n!=1}' "$w/$floor.evidence/facts.txt" || { echo 'FAIL: declared raw program was not actually measured';exit 1; }
 rc=0
 sh "$here/scripts/policy/artifact-observation.sh" verify --root "$r" --plan "$w/$floor.plan" --dist "$w/dist" --evidence "$w/$floor.evidence" --out "$w/$floor.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: raw program verification returned $rc expected $expected";cat "$w/error";exit 1; }
done
printf 'changed\n' >> "$w/dist/widget-1.2-mavericks.1"
rc=0
sh "$here/scripts/policy/artifact-observation.sh" verify --root "$r" --plan "$w/10.9.plan" --dist "$w/dist" --evidence "$w/10.9.evidence" --out "$w/stale.report" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/stale.report" ] || { echo 'FAIL: changed program retained conformance proof';exit 1; }
[ ! -e "$w/target-ran" ] || { echo 'FAIL: artifact inspection executed the target program';exit 1; }
printf 'PASS: policy-artifact-program\n'
