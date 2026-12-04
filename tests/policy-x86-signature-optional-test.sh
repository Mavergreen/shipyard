#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- native signature observations accept an unsigned 10.9 executable only in the x86_64 compatibility lane.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/x86-signature-optional.XXXXXX")
trap 'rm -rf "$w"' EXIT
cl=$(sh "$scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$scripts/fetch_sdk.sh")
LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;AR=$cl/bin/llvm-ar;NM=$cl/bin/llvm-nm;STRINGS=$cl/bin/llvm-strings
export LIPO OTOOL AR NM STRINGS
mkdir -p "$w/dist" "$w/repo"
printf 'widget\n' > "$w/programs"
printf 'int main(void) { return 0; }\n' > "$w/main.c"
check() {
 name=$1;verdict=$2;arch=$3;signature=$4
 sh "$scripts/artifact-facts.sh" "$w/dist" 1.2-mavericks.1 "$w/repo" --programs "$w/programs" > "$w/$name.facts"
 grep -qxF "macho-signature widget widget $arch $signature" "$w/$name.facts" ||
  { echo "FAIL: $name missing native signature evidence";cat "$w/$name.facts";exit 1; }
 sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/$name.tsv" < "$w/$name.facts" > "$w/log" 2>&1 ||
  { echo "FAIL: $name artifact conformance";cat "$w/log";exit 1; }
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="x86-signature-optional" && $3==want {n++} END{exit n!=1}' "$w/$name.tsv" ||
  { echo "FAIL: $name result did not report $verdict";cat "$w/$name.tsv";exit 1; }
}
"$cl/bin/clang" --no-default-config -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 \
 -isysroot "$sdk" -Wl,-platform_version,macos,10.9,10.9 -Wl,-no_adhoc_codesign "$w/main.c" -o "$w/dist/widget"
check unsigned-x86 pass x86_64 absent
digest=$(shasum -a 256 < "$w/dist/widget" | awk '{print $1}')
printf 'artifact\tprogram\tprogram\twidget\tx86_64\t0\t%s\n' "$digest" > "$w/inventory"
awk -F '\t' -f "$scripts/policy/artifact-fact-coverage.awk" "$w/inventory" FS=' ' "$w/unsigned-x86.facts"
sed '/^macho-signature /d' "$w/unsigned-x86.facts" > "$w/partial.facts"
if awk -F '\t' -f "$scripts/policy/artifact-fact-coverage.awk" "$w/inventory" FS=' ' "$w/partial.facts";then
 echo 'FAIL: a missing signature observation became an assumption that the program is unsigned'
 exit 1
fi
python3 -I "$here/tests/pure-go-fixtures.py" "$w/dist/widget" --thin --sdk 11.3 --no-buildinfo
check signed-arm not-applicable arm64 present
python3 -I "$here/tests/pure-go-fixtures.py" "$w/dist/widget" --thin --sdk 11.3 --no-buildinfo --unsigned
check unsigned-arm not-applicable arm64 absent
printf 'PASS: policy-x86-signature-optional\n'
