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
printf '#!/bin/sh\ncase "$0" in */nm-ok)exec "%s" "$@";;*)exit 1;;esac\n' "$NM" > "$w/nm-wrapper"
chmod 755 "$w/nm-wrapper"
ln -s "$w/nm-wrapper" "$w/nm-ok"
ln -s "$w/nm-wrapper" "$w/nm-broken"
NM=$w/nm-ok
export NM LIPO OTOOL STRINGS
for floor in 10.9 10.10;do
 expected=0;[ "$floor" = 10.9 ] || expected=1
 "$cl/bin/clang" --no-default-config -w -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -isysroot "$sdk" "-Wl,-platform_version,macos,$floor,10.9" "$w/main.c" -o "$w/dist/widget-1.2-mavericks.1"
 sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/no-package" --out "$w/$floor.plan"
 rc=0
 sh "$here/scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/$floor.plan" --dist "$w/dist" --evidence "$w/$floor.evidence" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: raw program floor $floor returned $rc expected $expected";cat "$w/error";if [ -f "$w/$floor.evidence/consumer.log" ];then cat "$w/$floor.evidence/consumer.log";fi;if [ -f "$w/$floor.evidence/observation.tsv" ];then cat "$w/$floor.evidence/observation.tsv";fi;exit 1; }
 awk '$1=="macho" && $2=="widget-1.2-mavericks.1" && $3==$2 && $4=="x86_64" {n++} END{exit n!=1}' "$w/$floor.evidence/facts.txt" || { echo 'FAIL: declared raw program was not actually measured';exit 1; }
 verdict=fail; [ "$expected" -ne 0 ] || verdict=pass
 awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="sdk-pin" && $3==verdict {n++} END{exit n!=1}' "$w/$floor.evidence/observation.tsv" \
  || { echo "FAIL: native program did not report sdk-pin $verdict";exit 1; }
 awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="compat-floor" && $3==verdict {n++} END{exit n!=1}' "$w/$floor.evidence/observation.tsv" \
  || { echo "FAIL: native program did not report compat-floor $verdict";exit 1; }
 rc=0
 sh "$here/scripts/policy/artifact-observation.sh" verify --root "$r" --plan "$w/$floor.plan" --dist "$w/dist" --evidence "$w/$floor.evidence" --out "$w/$floor.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: raw program verification returned $rc expected $expected";cat "$w/error";exit 1; }
 if [ "$floor" = 10.9 ];then
  sh "$here/scripts/policy/equivalence-observation.sh" produce --root "$r" --plan "$w/$floor.plan" --left "$w/dist" --right "$w/dist" --left-evidence "$w/$floor.evidence" --right-evidence "$w/$floor.evidence" --evidence "$w/program-equivalence" > "$w/out" 2> "$w/error" || { cat "$w/error";echo 'FAIL: no-package raw program equivalence';exit 1; }
  sh "$here/scripts/policy/equivalence-observation.sh" verify --root "$r" --plan "$w/$floor.plan" --left "$w/dist" --right "$w/dist" --left-evidence "$w/$floor.evidence" --right-evidence "$w/$floor.evidence" --evidence "$w/program-equivalence" --out "$w/program-equivalence.report" > "$w/out" 2> "$w/error" || { cat "$w/error";echo 'FAIL: no-package raw program equivalence verification';exit 1; }
  # spec: scripts/policy/artifact-readers.sh -- identical target bytes can behave
  #       differently through invocation aliases; only one delegates to genuine LLVM nm.
  NM=$w/nm-broken;export NM
  rc=0
  sh "$here/scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/$floor.plan" --dist "$w/dist" --evidence "$w/changed-invocation.evidence" > "$w/out" 2> "$w/error" || rc=$?
  [ "$rc" = 2 ] || { echo 'FAIL: broken reader invocation unexpectedly measured program';exit 1; }
  rc=0
  sh "$here/scripts/policy/artifact-observation.sh" verify --root "$r" --plan "$w/$floor.plan" --dist "$w/dist" --evidence "$w/$floor.evidence" --out "$w/changed-invocation.report" > "$w/out" 2> "$w/error" || rc=$?
  [ "$rc" = 2 ] && [ ! -e "$w/changed-invocation.report" ] || { echo "FAIL: changed reader invocation accepted old proof ($rc)";exit 1; }
  NM=$w/nm-ok;export NM
 fi
done
# spec: scripts/policy/explain/sdk-fetch-only.md -- a 10.9-floor binary carrying a fetch-only SDK version still fails per-slice conformance.
mkdir "$w/fetch-only"
name=widget-1.2-mavericks.1
"$cl/bin/clang" --no-default-config -w -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 \
 -isysroot "$sdk" -Wl,-platform_version,macos,10.9,26.1 "$w/main.c" -o "$w/fetch-only/$name"
printf '%s\n' "$name" > "$w/programs"
sh "$here/scripts/artifact-facts.sh" "$w/fetch-only" 1.2-mavericks.1 "$r" --programs "$w/programs" > "$w/fetch-only.facts"
rc=0
sh "$here/scripts/check-artifact-conformance.sh" --identity-observations "$w/fetch-only.report" \
 < "$w/fetch-only.facts" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" -eq 1 ] || { echo "FAIL: fetch-only SDK returned $rc";cat "$w/error";exit 1; }
grep -q 'records minos 10.9 sdk 26.1' "$w/error"
awk -F '\t' '$1=="result" && $2=="sdk-pin" && $3=="fail" {n++} END{exit n!=1}' "$w/fetch-only.report"

# spec: scripts/policy/explain/sdk-pin.md -- metadata-less legacy slices cannot prove the SDK used to compile them.
printf '%s\n' 'expected 1.2-mavericks.1' 'macho widget widget x86_64 OBJECT - - aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' \
 'macho widget plugin x86_64 KEXTBUNDLE - - bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' \
 'end-of-facts' > "$w/unrecorded.facts"
sh "$here/scripts/check-artifact-conformance.sh" --identity-observations "$w/unrecorded.report" \
 < "$w/unrecorded.facts" > "$w/out" 2> "$w/error" || { cat "$w/error";exit 1; }
awk -F '\t' '$1=="result" && $2=="sdk-pin" && $3=="not-applicable" && $5 ~ /^2 slices observed without usable SDK metadata/ {n++} END{exit n!=1}' "$w/unrecorded.report"

printf 'changed\n' >> "$w/dist/widget-1.2-mavericks.1"
rc=0
sh "$here/scripts/policy/artifact-observation.sh" verify --root "$r" --plan "$w/10.9.plan" --dist "$w/dist" --evidence "$w/10.9.evidence" --out "$w/stale.report" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/stale.report" ] || { echo 'FAIL: changed program retained conformance proof';exit 1; }
[ ! -e "$w/target-ran" ] || { echo 'FAIL: artifact inspection executed the target program';exit 1; }
printf 'PASS: policy-artifact-program\n'
