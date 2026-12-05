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
 name=$1;want=$2;verdict=$3;want_text=$4;want_relocation=$5
 sh "$here/scripts/artifact-facts.sh" "$w/dist" "$v" "$w/repo" > "$w/$name.facts"
 rc=0
 sh "$here/scripts/check-artifact-conformance.sh" --identity-observations "$w/$name.report" \
   < "$w/$name.facts" > "$w/$name.log" 2>&1 || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name conformance exit $rc, expected $want";cat "$w/$name.log";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="standalone-shape" && $3==want {n++} END{exit n!=1}' "$w/$name.report" ||
  { echo "FAIL: $name result did not report standalone-shape $verdict";cat "$w/$name.report";exit 1; }
 awk -F '\t' -v want="$want_text" '$1=="result" && $2=="standalone-text" && $3==want {n++} END{exit n!=1}' "$w/$name.report" ||
  { echo "FAIL: $name result did not report standalone-text $want_text";cat "$w/$name.report";exit 1; }
 awk -F '\t' -v want="$want_relocation" '$1=="result" && $2=="standalone-relocatable" && $3==want {n++} END{exit n!=1}' "$w/$name.report" ||
  { echo "FAIL: $name result did not report standalone-relocatable $want_relocation";cat "$w/$name.report";exit 1; }
}
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/stage_standalone.sh" "$w/stage" "$product" "$v" x86_64 "$asset" > "$w/stage.log" 2>&1 ||
 { cat "$w/stage.log";exit 1; }
observe actual 0 pass pass pass
tar -czf "$asset" -C "$w/malformed" "$top" extra
observe multiple-roots 1 fail pass pass
mkdir "$w/malformed/$top/bin"
printf '#!/bin/sh\ncat /usr/local/mavergreen/widget/config\n' > "$w/malformed/$top/bin/references-prefix"
tar -czf "$asset" -C "$w/malformed" "$top"
observe text-violation 1 pass fail fail
printf '## Conformance deviations\n- standalone-text:bin/references-prefix: The fixture intentionally names a package path\n' > "$w/repo/INGREDIENTS.md"
observe text-exempt 0 pass exempt-with-record exempt-with-record
ln -s /private/tmp/build/widget "$w/malformed/$top/bin/not-relocated"
tar -czf "$asset" -C "$w/malformed" "$top"
observe absolute-bin-link 1 fail exempt-with-record fail
rm -f "$w/malformed/$top/bin/not-relocated"
ln -s ../../outside "$w/malformed/$top/bin/escaped"
tar -czf "$asset" -C "$w/malformed" "$top"
observe escaping-relative-bin-link 1 fail exempt-with-record fail
rm -f "$w/malformed/$top/bin/escaped" "$w/malformed/$top/bin/references-prefix" "$w/repo/INGREDIENTS.md"
printf '#!/bin/sh\nprintf "relocated\\n"\n' > "$w/malformed/$top/bin/tool"
ln -s tool "$w/malformed/$top/bin/link"
ln -s link "$w/malformed/$top/bin/chain"
tar -czf "$asset" -C "$w/malformed" "$top"
observe valid-relative-chain 0 pass pass pass
printf '## Conformance deviations\n- standalone-text:bin/references-prefix: The fixture intentionally names a package path\n' > "$w/repo/INGREDIENTS.md"
tar -czf "$asset" -C "$w/malformed" "$top"
observe unused-text-deviation 1 pass fail pass
rm -f "$asset" "$w/repo/INGREDIENTS.md"
printf 'other release data\n' > "$w/dist/README"
observe absent 0 not-applicable not-applicable not-applicable
printf 'PASS: policy-standalone-shape\n'
