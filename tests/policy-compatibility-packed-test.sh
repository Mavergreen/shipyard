#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/compatibility-observation.sh -- fresh complete source-planned packed programs, strict native analysis and bound readers/analyzer/references are required; conformance alone cannot prove forbidden imports absent.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
phase=${SHIPYARD_TEST_ANALYSIS_PHASE:-final}
case "$phase" in final|before-sign);;*)exit 2;;esac
phase_command() {
 if [ "$phase" = final ];then "$@";else "$@" --phase "$phase";fi
}
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-packed.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
sed 's/widget/sdl3/g' "$w/context" > "$w/sdl3-context"
printf 'package\tpackage\tsdl3-{version}.pkg\tx86_64\nstandalone\tstandalone\tsdl3-{version}-macos-x86_64.tar.gz\tx86_64\n' > "$r/release-artifacts.tsv"
if [ "$phase" = before-sign ];then
 printf 'feed\tfeed\tsdl3.xml\t-\nnotes\tnotes\tRELEASE_NOTES.md\t-\n' >> "$r/release-artifacts.tsv"
fi
mkdir -p "$w/payload/usr/local/mavergreen/sdl3/bin" "$w/dist"
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$here/scripts/fetch_sdk.sh")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings;AR=$cl/bin/llvm-ar
export NM LIPO OTOOL STRINGS AR
printf 'extern int open(const char*,int,...); int main(void){open("%s/target-ran",1537,0600);return 99;}\n' "$w" > "$w/main.c"
printf 'extern int clock_gettime(int,void*); int main(void){return clock_gettime(0,0);}\n' > "$w/forbidden.c"
compile() {
 "$cl/bin/clang" --no-default-config -w -isysroot "$sdk" -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-undefined,dynamic_lookup -Wl,-platform_version,macos,10.9,10.9 "$1" -o "$2"
}
compile "$w/main.c" "$w/payload/usr/local/mavergreen/sdl3/bin/first"
compile "$w/main.c" "$w/payload/usr/local/mavergreen/sdl3/bin/second %20"
sh "$here/scripts/stage_product.sh" --stage "$w/payload" --product sdl3 --name SDL3 --version 1.2-mavericks.1 --scripts-out "$w/install-scripts" > "$w/staging.log" 2>&1
pack() {
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/payload" --identifier dev.mavergreen.sdl3 --version 1.2-mavericks.1 --install-location / --scripts "$w/install-scripts" --out "$w/component.pkg" > "$w/package.log" 2>&1
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/set_install_floor.sh" --identifier dev.mavergreen.sdl3 --title SDL3 --component "$w/component.pkg" --out "$w/dist/sdl3-1.2-mavericks.1.pkg" --host-arch x86_64 >> "$w/package.log" 2>&1
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/stage_standalone.sh" "$w/payload" sdl3 1.2-mavericks.1 x86_64 "$w/dist/sdl3-1.2-mavericks.1-macos-x86_64.tar.gz" > "$w/standalone.log" 2>&1
}
pack
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/sdl3-context" --out "$w/plan"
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
# spec: scripts/policy/compatibility-members.sh -- a failed hash of an expanded tree cannot become a blank but accepted witness.
mkdir "$w/hash-tools"
REAL_SHASUM=$(command -v shasum);export REAL_SHASUM
cat > "$w/hash-tools/shasum" <<'HASH'
#!/bin/sh
set -eu
w=$(mktemp "${TMPDIR:-/tmp}/failed-frame-hash.XXXXXX");trap 'rm -f "$w"' EXIT
cat > "$w"
if head -n 1 "$w" | grep -q '^schema';then exit 1;fi
"$REAL_SHASUM" "$@" < "$w"
HASH
chmod 755 "$w/hash-tools/shasum"
rc=0
PATH="$w/hash-tools:$PATH" sh "$here/scripts/policy/compatibility-members.sh" "$prerequisite/inventory.tsv" "$prerequisite/facts.txt" "$w/dist" "$r" "$w/hash-failed-members" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/hash-failed-members" ] || { echo "FAIL: failed expanded-tree hash returned $rc expected 2 without output";cat "$w/error";exit 1; }
saved_phase=$phase;phase=unknown
run produce unknown-phase 2
[ ! -e "$w/unknown-phase" ] || { echo 'FAIL: unknown phase created evidence';exit 1; }
phase=$saved_phase
run produce clean 0
run verify clean 0 --out "$w/clean-verified"
rule_id=packed-program-compatibility
[ "$phase" != before-sign ] || rule_id=$rule_id-before-sign
awk -F '\t' -v rule="$rule_id" '$1=="identity" && $2=="scope" && $3==rule "-observation" {scope=1} $1=="identity" && $2=="execution-authority" && $3=="none" {authority=1} $1=="result" && $2==rule && $3=="pass" {pass=1} END{exit !(scope && authority && pass)}' "$w/clean-verified" || { echo 'FAIL: packed observation scope/authority';exit 1; }
# spec: scripts/policy/compatibility-observation.sh -- saved member identities and expanded-tree mode/content witnesses cannot replace fresh extraction.
cp "$w/clean/programs.tsv" "$w/programs-saved"
sed '1d' "$w/programs-saved" > "$w/clean/programs.tsv"
run verify clean 2 --out "$w/omitted-member"
[ ! -e "$w/omitted-member" ] || { echo 'FAIL: omitted packed member retained proof';exit 1; }
cp "$w/programs-saved" "$w/clean/programs.tsv"
cp "$w/clean/trees.tsv" "$w/trees-saved"
printf 'package\tforged\n' > "$w/clean/trees.tsv"
run verify clean 2 --out "$w/forged-tree"
[ ! -e "$w/forged-tree" ] || { echo 'FAIL: forged expanded tree retained proof';exit 1; }
cp "$w/trees-saved" "$w/clean/trees.tsv"
compile "$w/forbidden.c" "$w/payload/usr/local/mavergreen/sdl3/bin/second %20"
pack
run verify clean 2 --out "$w/stale"
[ ! -e "$w/stale" ] || { echo 'FAIL: changed artifact retained proof';exit 1; }
conformance forbidden-conformance
run produce forbidden 1
run verify forbidden 1 --out "$w/forbidden-verified"
awk -F '\t' '$1=="observation" {n++;if($3=="pass")passed++;if($3=="fail")failed++} END{exit !(n==4 && passed==2 && failed==2)}' "$w/forbidden/native.tsv" || { echo 'FAIL: second-only forbidden packed import omitted';exit 1; }
cp "$w/forbidden/native.tsv" "$w/native-saved"
awk '$1=="observation" && !dropped++ {next} {print}' "$w/native-saved" > "$w/forbidden/native.tsv"
run verify forbidden 2 --out "$w/dropped"
[ ! -e "$w/dropped" ] || { echo 'FAIL: dropped native observation published verification';exit 1; }
cp "$w/native-saved" "$w/forbidden/native.tsv"
printf '\n' >> "$prerequisite/producer.log"
run verify forbidden 2 --out "$w/changed-prerequisite"
[ ! -e "$w/changed-prerequisite" ] || { echo 'FAIL: changed prerequisite accepted';exit 1; }
# spec: scripts/policy/compatibility-observation.sh -- program reads never execute the supplied artifact.
[ ! -e "$w/target-ran" ] || { echo 'FAIL: target ran';exit 1; }
printf 'PASS: policy-compatibility-packed\n'
