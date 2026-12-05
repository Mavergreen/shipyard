#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh -- verification adds bound runner observations to checkout and native artifact checks.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-runtime-tier.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w"
git -C "$r" remote add origin https://github.com/Mavergreen/widget.git
printf 'program\tprogram\twidget-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="package" {$3="false"} {print}' "$w/context" > "$w/no-package"
mkdir "$w/dist" "$r/tests" "$w/fake"
asset=$w/dist/widget-1.2-mavericks.1
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$here/scripts/fetch_sdk.sh")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings;AR=$cl/bin/llvm-ar
export NM LIPO OTOOL STRINGS AR
printf 'int main(void){return 0;}\n' > "$w/main.c"
"$cl/bin/clang" --no-default-config -w -isysroot "$sdk" -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-undefined,dynamic_lookup -Wl,-platform_version,macos,10.9,10.9 "$w/main.c" -o "$asset"
printf '#!/bin/sh\n# platform: host-agnostic\n"$SHIPYARD_TEST_INPUT" && printf "ran\n" >> runtime-runs\n' > "$r/tests/runtime.sh"
printf '/runtime-runs\n' >> "$r/.gitignore"
printf 'runtime\tprogram exits normally\tartifact,native-target\tartifact:program\ttests/runtime.sh\t-\n' > "$r/test-plan.tsv"
printf 'target\tDarwin/x86_64\t10.9\n' > "$r/test-target.tsv"
git -C "$r" add .
printf 'PASS\n' > "$w/fake/results.tsv"
fail() { printf 'FAIL: runtime tier: %s\n' "$1" >&2;cat "$w/out" "$w/error" >&2;exit 1; }
run() {
 want=$1; evidence=$2; rc=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records --dist "$w/dist" \
   --release-context "$w/no-package" --runtime "$evidence" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || fail "exit $rc, expected $want"
 sh "$here/scripts/policy/format.sh" validate "$w/out" || fail 'incomplete public report'
}
verdict() {
 awk -F '\t' -v id="$1" -v status="$2" '$1=="result" && $2==id && $3==status {found=1} END{exit !found}' "$w/out" || fail "missing $1 $2"
}

run 2 "$w/fake"
verdict artifact-coherent pass
verdict compat-symbols pass
verdict target-suites blocked
[ ! -e "$r/runtime-runs" ] || fail 'verification ran the candidate directly'

measure_native() {
 name=$1
 expected=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.source"
 source=$(shasum -a 256 < "$w/$name.source" | cut -c1-64)
 artifact=$(shasum -a 256 < "$asset" | cut -c1-64)
 printf 'schema\tshipyard-artifact-bindings/v1\nidentity\tsource-snapshot-sha256\t%s\nartifact\tprogram\t%s\t%s\nend\t2\n' "$source" "$asset" "$artifact" > "$w/bindings"
 sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/$name.source" --tier runtime --host Darwin/x86_64 --artifacts "$w/bindings" --out "$w/$name.plan"
 rc=0
 (cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/$name.plan" --artifacts "$w/bindings" --dist "$w/dist" --evidence "$w/$name") || rc=$?
 [ "$rc" = "$expected" ] || fail "native runner exit $rc, expected $expected"
}
if [ "$(uname -s)/$(uname -m)" = Darwin/x86_64 ];then
 measure_native measured 0
 run 0 "$w/measured"
 verdict target-suites pass
 verdict target-no-skip pass
 verdict target-runtime-host pass
 verdict bats-required not-applicable
 verdict crash-not-pass pass
 [ "$(cat "$r/runtime-runs")" = ran ] || fail 'runtime verification reran candidate code'
 cp -pR "$w/measured" "$w/wrong-host"
 awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="runtime-os-version" {$3="14.6.0"} {print}' \
  "$w/measured/plan.tsv" > "$w/wrong-host/plan.tsv"
 run 2 "$w/wrong-host"
 awk -F '\t' '$1=="result" && $2=="target-suites" && $3=="blocked" && $5~/Intel release runtime evidence/ {found=1} END{exit !found}' "$w/out"
 cp -pR "$w/measured" "$w/truncated"
 sed '$d' "$w/measured/results.tsv" > "$w/truncated/results.tsv"
 run 2 "$w/truncated"
 verdict target-suites blocked
 printf '\n' >> "$r/tests/runtime.sh"
 run 2 "$w/measured"
 verdict target-suites blocked
 printf '#!/bin/sh\n# platform: host-agnostic\nexit 77\n' > "$r/tests/runtime.sh"
 git -C "$r" add tests/runtime.sh
 measure_native skipped 1
 run 1 "$w/skipped"
 verdict target-suites fail
 verdict target-no-skip fail
fi
printf 'PASS: policy-runtime-tier\n'
