#!/bin/sh
# platform: host-agnostic
# spec: scripts/assert_binary_compatible.sh -- real artifact-bound Objective-C provider evidence belongs only to its declared artifact; a valid directory with invalid provider metadata cannot be ignored.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
T=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-provider.XXXXXX");trap 'rm -rf "$T"' EXIT
FX=$here/tests/fixtures/objc-api
SDK=$(sh "$here/scripts/fetch_sdk.sh" --arch x86_64)
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
refs=$(sh "$here/scripts/objc-reference-dir.sh")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings
export NM LIPO OTOOL STRINGS
cc() { "$cl/bin/clang" --no-default-config -w -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -isysroot "$SDK" -mmacosx-version-min=10.9 -O1 "$@"; }
sha() { shasum -a 256 < "$1" | cut -c1-64; }
. "$here/tests/lib/objc_fixture_provider.sh"
mkdir -p "$T/provider/lib" "$T/provider/share/recaulk" "$T/objects" "$T/root" "$T/repo"
for module in provider-register provider-impl;do cc -Os -fPIC -c "$FX/$module.c" -o "$T/objects/$module.o";done
"$cl/bin/llvm-libtool-darwin" -static -o "$T/provider/lib/libfixture-objc.a" "$T/objects/provider-impl.o" "$T/objects/provider-register.o"
printf '%s  provider-register.c\n%s  provider-impl.c\n' "$(sha "$FX/provider-register.c")" "$(sha "$FX/provider-impl.c")" > "$T/fixture-receipt"
FIXTURE_COMPILER_IDENTITY=$("$cl/bin/clang" --version | head -n 1)
declare_prefix "$T/provider" "$T/fixture-receipt"
grep -F "\"compiler_identity\" : \"$FIXTURE_COMPILER_IDENTITY\"" "$T/provider/share/recaulk/objc-providers.json" > /dev/null || { echo 'FAIL: portable provider fixture misidentified its actual compiler';exit 1; }
sh "$here/scripts/objc-provider-link-args.sh" --prefix "$T/provider" --link-map "$T/linked.map" > "$T/link-args"
set --
while IFS= read -r argument;do set -- "$@" "$argument";done < "$T/link-args"
cc "$FX/provider-consumer.m" "$@" -o "$T/root/provided"
sh "$here/scripts/objc-build-evidence.sh" --artifact "$T/root/provided" --prestrip "$T/root/provided" --source-root "$FX" --link-map "$T/linked.map" --provider-prefix "$T/provider" --references "$refs" --output "$T/build-evidence.json"
printf 'int main(void){return 99;}\n' > "$T/main.c";cc "$T/main.c" -o "$T/root/plain"
MAVERICKS_DEVIATIONS_ROOT="$T/repo" MAVERGREEN_OBJC_STRICT=1 MAVERGREEN_OBJC_ROOT="$T/root" MAVERGREEN_OBJC_REFERENCES="$refs" MAVERGREEN_OBJC_BUILD_EVIDENCE="$T/build-evidence.json" MAVERGREEN_OBJC_PROVIDER_PREFIX="$T/provider" sh "$here/scripts/assert_binary_compatible.sh" "$T/root/provided" > "$T/single.out" 2> "$T/single.error" || { cat "$T/single.error";echo 'FAIL: actual standalone strict provider prerequisite';exit 1; }
frame() {
 prefix=$1
 printf 'schema\tshipyard-compatibility-inputs/v1\nartifact\tplain\t%s\tx86_64\t%s\nartifact\tprovided\t%s\tx86_64\t%s\ncontext\tplain\treferences\t%s\ncontext\tprovided\treferences\t%s\ncontext\tprovided\tbuild-evidence\t%s\ncontext\tprovided\tprovider-prefix\t%s\nend\t6\n' "$T/root/plain" "$T/root" "$T/root/provided" "$T/root" "$refs" "$refs" "$T/build-evidence.json" "$prefix" > "$T/frame"
}
frame "$T/provider"
MAVERICKS_DEVIATIONS_ROOT="$T/repo" sh "$here/scripts/assert_binary_compatible.sh" --subjects "$T/frame" --observations "$T/observations" > "$T/out" 2> "$T/error" || { cat "$T/error";echo 'FAIL: actual per-artifact provider contexts';exit 1; }
mkdir -p "$T/invalid-provider/share/recaulk"
printf '{broken provider metadata\n' > "$T/invalid-provider/share/recaulk/objc-providers.json"
frame "$T/invalid-provider"
rc=0
MAVERICKS_DEVIATIONS_ROOT="$T/repo" sh "$here/scripts/assert_binary_compatible.sh" --subjects "$T/frame" --observations "$T/invalid" > "$T/out" 2> "$T/error" || rc=$?
[ "$rc" = 4 ] && [ ! -e "$T/invalid" ] || { echo "FAIL: existing invalid provider context returned $rc or published observations";cat "$T/error";exit 1; }
frame "$T/provider"
awk -F '\t' -v receipt="$T/fixture-receipt" 'BEGIN{OFS="\t"} $1=="end" {print "context","provided","source-receipt",receipt;$2++} {print}' "$T/frame" > "$T/invalid-receipt-frame"
rc=0
MAVERICKS_DEVIATIONS_ROOT="$T/repo" sh "$here/scripts/assert_binary_compatible.sh" --subjects "$T/invalid-receipt-frame" --observations "$T/invalid-receipt" > "$T/out" 2> "$T/error" || rc=$?
[ "$rc" = 4 ] && [ ! -e "$T/invalid-receipt" ] && grep -q 'malformed-source-receipt' "$T/error" || { echo "FAIL: malformed source receipt context returned $rc";cat "$T/error";exit 1; }
cc "$FX/provider-consumer.m" -framework AppKit -o "$T/root/unprovided"
mkdir "$T/blocked-reports" "$T/repo/compat"
rc=0
MAVERICKS_DEVIATIONS_ROOT="$T/repo" MAVERGREEN_OBJC_STRICT=1 MAVERGREEN_OBJC_ROOT="$T/root" MAVERGREEN_OBJC_REFERENCES="$refs" MAVERGREEN_OBJC_REPORT_DIR="$T/blocked-reports" sh "$here/scripts/assert_binary_compatible.sh" "$T/root/unprovided" > "$T/out" 2> "$T/error" || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: real unsupported Objective-C fixture returned $rc";cat "$T/error";exit 1; }
selector=openURLs:withApplicationAtURL:options:configuration:error:
finding=$(grep -F "\"selector\": \"$selector\"" "$T/blocked-reports"/*)
finding_id=$(printf '%s\n' "$finding" | sed -n 's/.*"id": "\([^"]*\)".*/\1/p')
site=$(printf '%s\n' "$finding" | sed -n 's/.*"site": "\([^"]*\)".*/\1/p')
function=$(printf '%s\n' "$finding" | sed -En 's/.*"function": ("[^"]*"|null).*/\1/p')
[ -n "$finding_id" ] && [ -n "$site" ] && [ -n "$function" ] || { echo 'FAIL: actual native analyzer did not identify its blocking finding';exit 1; }
printf '{"schema":1,"kind":"objc-exceptions","records":[{"id":"fixture-launch","artifact_glob":"unprovided","class":"NSWorkspace","kind":"-","selector":"%s","finding":{"id":"%s","site":"%s","function":%s},"evidence":{"artifact_sha256":"%s","build_evidence_sha256":null,"source_revision":null,"patches_sha256":null},"basis":{"kind":"false-positive","proof":"fixture returns before send unless argc exceeds 99"},"reviewer":"Fixture Reviewer","review_reason":"fixture-only review","retire_when":"fixture is removed"}]}\n' "$selector" "$finding_id" "$site" "$function" "$(sha "$T/root/unprovided")" > "$T/repo/compat/exceptions.json"
printf '# Ingredients\n\n## Conformance deviations\n\n- objc-api:unprovided: evidence=compat/exceptions.json#fixture-launch fixture-only review\n' > "$T/repo/INGREDIENTS.md"
frame "$T/provider"
awk -F '\t' -v artifact="$T/root/unprovided" 'BEGIN{OFS="\t"} $1=="artifact" && $2=="plain" {$3=artifact} {print}' "$T/frame" > "$T/reviewed-frame"
MAVERICKS_DEVIATIONS_ROOT="$T/repo" sh "$here/scripts/assert_binary_compatible.sh" --subjects "$T/reviewed-frame" --observations "$T/reviewed" > "$T/out" 2> "$T/error" || { cat "$T/error";echo 'FAIL: actual scoped Objective-C exception was not counted over the full set';exit 1; }
awk -F '\t' '$1=="artifact" && $2=="plain" {next} $1=="context" && $2=="plain" {next} $1=="end" {$2-=2} {if($1=="end")printf "end\t%s\n",$2;else print}' "$T/reviewed-frame" > "$T/without-reviewed"
rc=0
MAVERICKS_DEVIATIONS_ROOT="$T/repo" sh "$here/scripts/assert_binary_compatible.sh" --subjects "$T/without-reviewed" --observations "$T/unused-review" > "$T/out" 2> "$T/error" || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: omitted reviewed artifact did not leave an unused declaration ($rc)";cat "$T/error";exit 1; }
awk -F '\t' '$1=="unused" && $2=="objc-api" && $3==1 {unused=1} END{exit !unused}' "$T/unused-review" || { echo 'FAIL: actual unused Objective-C declaration was not recorded';exit 1; }
printf 'PASS: policy-compatibility-provider\n'
