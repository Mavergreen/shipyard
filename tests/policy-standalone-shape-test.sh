#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- validated standalone archive structure contributes a separate artifact verdict.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/standalone-shape.XXXXXX")
trap 'rm -rf "$w"' EXIT
v=1.2-mavericks.1;product=widget
top=$product-$v
asset=$w/dist/$top-macos-x86_64.tar.gz
mkdir -p "$w/stage/usr/local/mavergreen/$product/share" "$w/dist" "$w/repo" "$w/malformed/$top"
printf 'fixture\n' > "$w/stage/usr/local/mavergreen/$product/share/readme"
printf 'unsafe extra root\n' > "$w/malformed/extra"
printf 'valid tree\n' > "$w/malformed/$top/readme"
observe() {
 name=$1;want=$2;verdict=$3
 sh "$here/scripts/artifact-facts.sh" "$w/dist" "$v" "$w/repo" > "$w/$name.facts"
 rc=0
 sh "$here/scripts/check-artifact-conformance.sh" --identity-observations "$w/$name.report" \
   < "$w/$name.facts" > "$w/$name.log" 2>&1 || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name conformance exit $rc, expected $want";cat "$w/$name.log";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="standalone-shape" && $3==want {n++} END{exit n!=1}' "$w/$name.report" ||
  { echo "FAIL: $name result did not report standalone-shape $verdict";cat "$w/$name.report";exit 1; }
}
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/stage_standalone.sh" "$w/stage" "$product" "$v" x86_64 "$asset" > "$w/stage.log" 2>&1 ||
 { cat "$w/stage.log";exit 1; }
observe actual 0 pass
tar -czf "$asset" -C "$w/malformed" "$top" extra
observe multiple-roots 1 fail
rm -f "$asset"
printf 'other release data\n' > "$w/dist/README"
observe absent 0 not-applicable
printf 'PASS: policy-standalone-shape\n'
