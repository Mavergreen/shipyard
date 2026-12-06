#!/bin/sh
# platform: host-agnostic
# spec: scripts/artifact-facts.sh -- native Mach-O scan and Go readback produce typed trimpath conclusions.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-go-trimpath.XXXXXX")
trap 'rm -rf "$w"' EXIT
cl=$(sh "$scripts/fetch_clang22.sh" "$here/components/clang22")
LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;AR=$cl/bin/llvm-ar;NM=$cl/bin/llvm-nm;STRINGS=$cl/bin/llvm-strings
export LIPO OTOOL AR NM STRINGS
version=1.2-mavericks.1
top=widget-$version
asset=$top-macos-arm64.tar.gz
mkdir -p "$w/$top/bin" "$w/dist" "$w/repo"
ordinary() {
 ordinary_case=$1; ordinary_expected=$2
 ordinary_status=0
 sh "$scripts/check-artifact-conformance.sh" < "$w/$ordinary_case.facts" > "$w/ordinary.log" 2>&1 || ordinary_status=$?
 [ "$ordinary_status" = "$ordinary_expected" ] ||
  { echo "FAIL: $ordinary_case ordinary exit $ordinary_status, expected $ordinary_expected";cat "$w/ordinary.log";exit 1; }
}
check() {
 name=$1; want_status=$2; want_verdict=$3; want_fact=$4; shift 4
 python3 -I "$here/tests/pure-go-fixtures.py" "$w/$top/bin/go" --thin --sdk 11.3 "$@"
 chmod 755 "$w/$top/bin/go"
 tar -czf "$w/dist/$asset" -C "$w" "$top"
 sh "$scripts/artifact-facts.sh" "$w/dist" "$version" "$w/repo" > "$w/$name.facts"
 if [ "$want_fact" != '-' ];then
  grep -qxF "go-trimpath $asset $top/bin/go arm64 $want_fact" "$w/$name.facts"
 fi
 status=0
 sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/$name.tsv" < "$w/$name.facts" > "$w/log" 2>&1 || status=$?
 [ "$status" = "$want_status" ] || { echo "FAIL: $name exit $status, expected $want_status";cat "$w/log";exit 1; }
 awk -F '\t' -v want="$want_verdict" '$1=="result" && $2=="go-trimpath" && $3==want {n++} END{exit n!=1}' "$w/$name.tsv" ||
  { echo "FAIL: $name omitted go-trimpath verdict $want_verdict";cat "$w/$name.tsv";exit 1; }
 ordinary "$name" "$want_status"
}
check trimmed 0 pass yes --trimpath
check missing 1 fail no
check truncated 1 fail unreadable --trimpath --truncated-buildinfo
check non-go 0 not-applicable - --no-buildinfo
printf '## Conformance deviations\n- go-trimpath:usr/local/mavergreen/widget/bin/go: Fixture with recorded workaround; exit: when the compiler is rebuilt\n' > "$w/repo/INGREDIENTS.md"
check scoped 0 exempt-with-record no
printf 'artifact\tstandalone\tstandalone\t%s\n' "$asset" > "$w/inventory"
awk -F '\t' -f "$scripts/policy/artifact-fact-coverage.awk" "$w/inventory" FS=' ' "$w/trimmed.facts"
sed '/^go-trimpath-scan /d' "$w/trimmed.facts" > "$w/partial.facts"
if awk -F '\t' -f "$scripts/policy/artifact-fact-coverage.awk" "$w/inventory" FS=' ' "$w/partial.facts";then
 echo 'FAIL: incomplete scan evidence was accepted'
 exit 1
fi
ordinary partial 2
grep -qF 'complete Go build-info scan facts are required' "$w/ordinary.log"
sed '/^go-trimpath /d' "$w/missing.facts" > "$w/no-verdict.facts"
ordinary no-verdict 2
grep -qF 'complete Go build-info scan facts are required' "$w/ordinary.log"
awk '$1=="go-trimpath-scans-complete" {next}
     $1=="go-trimpath-scan" {print $1,$2,$3;next}
     {print}' "$w/trimmed.facts" > "$w/legacy.facts"
ordinary legacy 0
printf 'PASS: policy-artifact-go-trimpath\n'
