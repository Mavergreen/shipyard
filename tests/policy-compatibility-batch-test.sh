#!/bin/sh
# platform: host-agnostic
# spec: scripts/assert_binary_compatible.sh -- strict batch checks use each artifact's declared architecture/provider context and count actual exception use over the complete input set.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-batch.XXXXXX");trap 'rm -rf "$w"' EXIT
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
second_arch=x86_64
frame genuine complete none
run genuine 0
genuine_observations=$last_observations
second_arch=arm64
frame wrong-arch complete none
run wrong-arch 1
second_arch=x86_64
frame missing-provider complete missing-provider
run missing-provider 4
compile x86_64-apple-macos10.9 10.10 10.9 second
second_arch=x86_64
printf '# Ingredients\n\n## Conformance deviations\n\n- sdk-pin:*/second: reviewed second-artifact metadata fixture; retire with fixture\n' > "$w/repo/INGREDIENTS.md"
frame scoped complete none
run scoped 0
awk -F '\t' 'NR==1{if($1!="schema" || $2!="shipyard-compatibility-observations/v1")bad=1}
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="observation" {n++;if($2=="first" && $3=="pass" && $4==0 && $5==1)first=1;if($2=="second" && $3=="pass" && $4==1 && $5==1)second=1}
 $1=="summary" && $2=="pass" && $3==2 && $4==0 && $5==0 {summary=1}
 $1=="end" && $2==7 {complete=1}
 END{exit bad || authority!=1 || n!=2 || !first || !second || !summary || !complete}' "$last_observations" || { echo 'FAIL: whole-set sidecar lost actual per-artifact exception use';exit 1; }
frame unused first none
run unused 1
rm "$w/repo/INGREDIENTS.md"
run scoped 1
sed '$d' "$w/scoped" > "$w/truncated"
run truncated 2
awk -F '\t' 'BEGIN{OFS="\t"} $1=="context" {$3="analyzer-command"} {print}' "$w/scoped" > "$w/untrusted-analyzer"
run untrusted-analyzer 2
cp "$genuine_observations" "$w/saved"
rc=0
MAVERICKS_DEVIATIONS_ROOT="$w/repo" sh "$here/scripts/assert_binary_compatible.sh" --subjects "$w/genuine" --observations "$genuine_observations" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && cmp -s "$w/saved" "$genuine_observations" || { echo 'FAIL: native batch overwrote existing observations';exit 1; }
cp -R "$here/scripts" "$w/trusted"
mkdir "$w/components";cp -R "$here/components/drydock" "$w/components/drydock"
# spec: scripts/lib/compatibility-batch.sh -- skipping the only failing artifact must not reach a clean aggregate.
awk '/^ artifact_digest=/ {printf " [ %c$id%c != second ] || continue\n",34,34} {print}' "$w/trusted/lib/compatibility-batch.sh" > "$w/mutant"
cp "$w/mutant" "$w/trusted/lib/compatibility-batch.sh"
grep -F -x ' [ "$id" != second ] || continue' "$w/trusted/lib/compatibility-batch.sh" > /dev/null || { echo 'FAIL: dropped-artifact mutation was not installed';exit 1; }
rc=0
MAVERICKS_DEVIATIONS_ROOT="$w/repo" sh "$w/trusted/assert_binary_compatible.sh" --subjects "$w/scoped" --observations "$w/dropped" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/dropped" ] && grep -q 'not every artifact completed its native check' "$w/error" || { echo "FAIL: dropped actual artifact returned $rc or published observations";cat "$w/error";exit 1; }
cp "$here/scripts/lib/compatibility-batch.sh" "$w/trusted/lib/compatibility-batch.sh"
# spec: scripts/lib/compatibility-measurement.awk -- a native success status cannot replace a missing completion record.
awk '!/^ printf .observation/ {print}' "$w/trusted/assert_binary_compatible.sh" > "$w/mutant"
cp "$w/mutant" "$w/trusted/assert_binary_compatible.sh"
rc=0
MAVERICKS_DEVIATIONS_ROOT="$w/repo" sh "$w/trusted/assert_binary_compatible.sh" --subjects "$w/genuine" --observations "$w/missing-record" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/missing-record" ] && grep -q 'native completion measurement is invalid' "$w/error" || { echo "FAIL: missing native completion returned $rc or published observations";cat "$w/error";exit 1; }
mkdir "$w/host-prefix" "$w/reader"
printf '%s\n' "$cl/bin/llvm-ar" > "$w/reader/expected-ar"
printf '%s\n' "$w/host-prefix" > "$w/reader/expected-prefix"
printf '%s\n' "$cl/bin/llvm-nm" > "$w/reader/real-nm"
cat > "$w/reader/nm" <<'READER'
#!/bin/sh
dir=$(CDPATH='' cd "${0%/*}" && pwd -P)
IFS= read -r expected_ar < "$dir/expected-ar"
IFS= read -r expected_prefix < "$dir/expected-prefix"
IFS= read -r real_nm < "$dir/real-nm"
[ "${AR-}" = "$expected_ar" ] && [ "${SHIPYARD_MG_PREFIX-}" = "$expected_prefix" ] || exit 8
[ "${GH_TOKEN+x}" != x ] && [ "${GITHUB_TOKEN+x}" != x ] || exit 8
exec "$real_nm" "$@"
READER
chmod 755 "$w/reader/nm"
NM=$w/reader/nm;AR=$cl/bin/llvm-ar;SHIPYARD_MG_PREFIX=$w/host-prefix
export NM AR SHIPYARD_MG_PREFIX
frame reader-context first none
GH_TOKEN=fixture-not-secret GITHUB_TOKEN=fixture-not-secret run reader-context 0
printf 'PASS: policy-compatibility-batch\n'
