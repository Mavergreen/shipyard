#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-standalone-archive.sh -- native dylib install-name observations retain exact scoped outcomes.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/standalone-install-name.XXXXXX")
trap 'rm -rf "$w"' EXIT
cl=$(sh "$scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$scripts/fetch_sdk.sh")
LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;AR=$cl/bin/llvm-ar;NM=$cl/bin/llvm-nm;STRINGS=$cl/bin/llvm-strings
export LIPO OTOOL AR NM STRINGS
cc() {
 "$cl/bin/clang" --no-default-config -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" \
  -target x86_64-apple-macos10.9 -isysroot "$sdk" -Wl,-platform_version,macos,10.9,10.9 "$@"
}
version=1.2-mavericks.1
top=widget-$version
asset=$top-macos-x86_64.tar.gz
mkdir -p "$w/$top/lib" "$w/dist" "$w/repo"
printf 'int library_function(void) { return 0; }\n' > "$w/lib.c"
check() {
 name=$1;id=$2;want_status=$3;want_verdict=$4;shift 4
 cc -dynamiclib -install_name "$id" "$w/lib.c" -o "$w/$top/lib/libfoo.dylib"
 if [ "${1-}" = load ];then
  mkdir -p "$w/$top/bin"
  printf 'int library_function(void); int main(void) { return library_function(); }\n' > "$w/main.c"
  cc "$w/main.c" "$w/$top/lib/libfoo.dylib" -o "$w/$top/bin/tool"
 fi
 tar -czf "$w/dist/$asset" -C "$w" "$top"
 sh "$scripts/artifact-facts.sh" "$w/dist" "$version" "$w/repo" > "$w/$name.facts"
 status=0
 sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/$name.tsv" < "$w/$name.facts" > "$w/log" 2>&1 || status=$?
 [ "$status" = "$want_status" ] || { echo "FAIL: $name exit $status, expected $want_status";cat "$w/log";exit 1; }
 awk -F '\t' -v want="$want_verdict" '$1=="result" && $2=="standalone-install-name" && $3==want {n++} END{exit n!=1}' "$w/$name.tsv" ||
  { echo "FAIL: $name omitted standalone-install-name $want_verdict";cat "$w/$name.tsv";exit 1; }
}
check relative @rpath/libfoo.dylib 0 pass
own=/usr/local/mavergreen/widget/lib/libfoo.dylib
check unrecorded "$own" 1 fail
printf '## Conformance deviations\n- standalone-install-name:*/widget/lib/libfoo.dylib: One runtime is loaded per process\n' > "$w/repo/INGREDIENTS.md"
check own "$own" 0 exempt-with-record
check wrong /usr/local/mavergreen/widget/lib/libother.dylib 1 fail
check unused @rpath/libfoo.dylib 1 fail
check unexcused-load "$own" 1 exempt-with-record load
grep -q 'loads /usr/local/mavergreen/widget/lib/libfoo.dylib' "$w/log"
printf 'PASS: policy-standalone-install-name\n'
