#!/bin/sh
# platform: host-agnostic
# spec: scripts/assert_binary_compatible.sh -- optional single-artifact observations report an actually completed strict measurement without changing default output or interpreting saved paths.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-observations.XXXXXX");trap 'rm -rf "$w"' EXIT
mkdir "$w/root" "$w/repo"
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
refs=$(sh "$here/scripts/objc-reference-dir.sh")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings
export NM LIPO OTOOL STRINGS
printf 'int main(void){return 99;}\n' > "$w/main.c"
compile() {
 "$cl/bin/clang" --no-default-config -w -nostdlib -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-e,_main "-Wl,-platform_version,macos,$1,10.9" "$w/main.c" -o "$w/root/program"
}
run() {
 name=$1;expected=$2;shift 2;rc=0
 MAVERICKS_DEVIATIONS_ROOT="$w/repo" MAVERGREEN_OBJC_STRICT=1 MAVERGREEN_OBJC_ROOT="$w/root" MAVERGREEN_OBJC_REFERENCES="$refs" sh "$here/scripts/assert_binary_compatible.sh" "$@" > "$w/$name.out" 2> "$w/$name.error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: compatibility observations $name returned $rc expected $expected";cat "$w/$name.out" "$w/$name.error";exit 1; }
}
compile 10.9
run legacy 0 "$w/root/program"
run measured 0 --observations "$w/measurement" "$w/root/program"
cmp -s "$w/legacy.out" "$w/measured.out" || { echo 'FAIL: observation option changed default guard stdout';exit 1; }
awk -F '\t' 'NR==1 {if($1!="schema" || $2!="shipyard-compatibility-measurement/v1")bad=1} $1=="identity" && $2=="objc-mode" && $3=="strict" {strict=1} $1=="observation" && NF==6 && $2=="artifact" && $3=="pass" && $4==1 && $5==0 && $6==1 {measured=1} END{exit bad || !strict || !measured}' "$w/measurement" || { echo 'FAIL: real strict measurement was not accounted';exit 1; }

# spec: scripts/assert_binary_compatible.sh -- a complete-frame marker cannot bless another artifact or reference set.
cat > "$w/wrong-input-analyzer" <<'SH'
#!/bin/sh
while [ "$#" -gt 0 ];do
 if [ "$1" = --report ];then
  cat "$OBJC_FIXTURE_REPORT" > "$2"
  exit 0
 fi
 shift 2
done
exit 2
SH
chmod +x "$w/wrong-input-analyzer"
OBJC_COMPAT=$w/wrong-input-analyzer; OBJC_FIXTURE_REPORT=$w/wrong-input-report
export OBJC_COMPAT OBJC_FIXTURE_REPORT
artifact_sha=$(shasum -a 256 < "$w/root/program")
references_sha=$(shasum -a 256 < "$refs/manifest.json")
zeros=0000000000000000000000000000000000000000000000000000000000000000
incorrect_report() {
 printf '{"mode": "strict", "complete_within_boundary": true, "inputs": {"artifact": {"path": "program", "sha256": "%s"}, "references": {"manifest_sha256": "%s"}}, "findings": []}\n' "$1" "$2" > "$OBJC_FIXTURE_REPORT"
}
incorrect_report "$zeros" "${references_sha%% *}"
run other-artifact 4 --observations "$w/other-artifact" "$w/root/program"
[ ! -e "$w/other-artifact" ] && grep -q 'does not bind the analyzed artifact and reference manifest' "$w/other-artifact.error"
incorrect_report "${artifact_sha%% *}" "$zeros"
run other-references 4 --observations "$w/other-references" "$w/root/program"
[ ! -e "$w/other-references" ] && grep -q 'does not bind the analyzed artifact and reference manifest' "$w/other-references.error"
unset OBJC_COMPAT OBJC_FIXTURE_REPORT
run existing 2 --observations "$w/measurement" "$w/root/program"
run pollutes-input 2 --observations "$w/root/measurement" "$w/root/program"
[ ! -e "$w/root/measurement" ] || { echo 'FAIL: observations polluted shipped root';exit 1; }
compile 10.10
run failed 1 --observations "$w/failure" "$w/root/program"
awk -F '\t' '$1=="observation" && $3=="fail" {failed=1} END{exit !failed}' "$w/failure" || { echo 'FAIL: completed failed guard lost observations';exit 1; }
printf '# Ingredients\n\n## Conformance deviations\n\n- sdk-pin:*/absent: unused unrelated fixture declaration\n- sdk-pin:*/program: reviewed fixture metadata; retire with fixture\n' > "$w/repo/INGREDIENTS.md"
run excused 0 --observations "$w/excused" "$w/root/program"
awk -F '\t' '$1=="event" {n++;if($2!="sdk-pin" || $3!=2)bad=1} $1=="observation" && $5==1 {excused=1} END{exit bad || n!=1 || !excused}' "$w/excused" || { echo 'FAIL: actual exception use lost its source declaration';exit 1; }
compile 10.9
run merely-matches 0 --observations "$w/merely-matches" "$w/root/program"
awk -F '\t' '$1=="event" {bad=1} END{exit bad}' "$w/merely-matches" || { echo 'FAIL: filename matching was counted as actual exception use';exit 1; }
NM=$w/missing-nm;export NM
run reader-failed 4 --observations "$w/reader-failed" "$w/root/program"
[ ! -e "$w/reader-failed" ] || { echo 'FAIL: cannot-measure reader failure published observations';exit 1; }
NM=$cl/bin/llvm-nm;export NM
cp -R "$here/scripts" "$w/trusted"
mkdir "$w/components";cp -R "$here/components/drydock" "$w/components/drydock"
# spec: scripts/assert_binary_compatible.sh -- remove only the normal-path actual completion acknowledgement; a successful analyzer alone cannot replace it.
awk '$0!="  compat_record_complete" {print}' "$w/trusted/assert_binary_compatible.sh" > "$w/mutant"
cp "$w/mutant" "$w/trusted/assert_binary_compatible.sh"
rc=0
MAVERICKS_DEVIATIONS_ROOT="$w/repo" MAVERGREEN_OBJC_STRICT=1 MAVERGREEN_OBJC_ROOT="$w/root" MAVERGREEN_OBJC_REFERENCES="$refs" sh "$w/trusted/assert_binary_compatible.sh" --observations "$w/incomplete" "$w/root/program" > "$w/mutation.out" 2> "$w/mutation.error" || rc=$?
[ "$rc" = 4 ] && [ ! -e "$w/incomplete" ] || { echo "FAIL: incomplete native measurement returned $rc or published observations";cat "$w/mutation.error";exit 1; }
printf 'PASS: policy-compatibility-observations\n'
