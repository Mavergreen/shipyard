#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- every published package variant is matched with one actual build record before shared values are compared.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/variant-inputs.XXXXXX")
trap 'rm -rf "$w"' EXIT
version=1.26.8-mavericks.2
native=go126-$version.pkg
cross=go126-cross-$version.pkg
mkdir -p "$w/dist" "$w/repo"
printf '## Conformance deviations\n- no-standalone: the fixture only contains documentation\n' > "$w/repo/INGREDIENTS.md"
package() {
 product=$1;line=$2;stage=$w/$product;identifier=$(sh "$scripts/product-name.sh" identifier "$product")
 mkdir -p "$stage/usr/local/mavergreen/$product/share"
 printf 'fixture documentation\n' > "$stage/usr/local/mavergreen/$product/share/readme"
 sh "$scripts/stage_product.sh" --stage "$stage" --product "$product" --name Fixture --version "$version" \
  --line "$line" --scripts-out "$w/installer-$product" > "$w/build-log" 2>&1 || { cat "$w/build-log";exit 1; }
 SOURCE_DATE_EPOCH=1700000000 sh "$scripts/build_component_pkg.sh" --root "$stage" --identifier "$identifier" \
  --version "$version" --install-location / --out "$w/$product.component.pkg" >> "$w/build-log" 2>&1 || { cat "$w/build-log";exit 1; }
 SOURCE_DATE_EPOCH=1700000000 sh "$scripts/set_install_floor.sh" --base-version 1.0.0 --identifier "$identifier" \
  --title Fixture --component "$w/$product.component.pkg" --out "$w/dist/$product-$version.pkg" \
  --host-arch x86_64 >> "$w/build-log" 2>&1 || { cat "$w/build-log";exit 1; }
}
package go126 126
package go126-cross 126-cross
writer=$scripts/build-info.sh
native_record=$w/dist/build-info-native.txt;cross_record=$w/dist/build-info-cross.txt
sh "$writer" "$native_record" variant=native prefix=/usr/local/mavergreen/go126 arch=x86_64 ca=cc shim=1.2 native_only=present
sh "$writer" "$cross_record" variant=cross "pkg=$cross" arch=arm64 ca=cc shim=1.2
cp "$cross_record" "$w/baseline"
check() {
 name=$1;want_status=$2;want_verdict=$3
 GITHUB_REPOSITORY=Mavergreen/golang-126 sh "$scripts/artifact-facts.sh" "$w/dist" "$version" "$w/repo" > "$w/$name.facts"
 status=0
 sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/$name.tsv" < "$w/$name.facts" > "$w/log" 2>&1 || status=$?
 [ "$status" = "$want_status" ] || { echo "FAIL: $name exit $status, expected $want_status";cat "$w/log";exit 1; }
 awk -F '\t' -v want="$want_verdict" '$1=="result" && $2=="variant-inputs-agree" && $3==want {n++} END{exit n!=1}' "$w/$name.tsv" ||
  { echo "FAIL: $name omitted variant-inputs-agree $want_verdict";cat "$w/$name.tsv";exit 1; }
}
check agree 0 pass
sh "$writer" "$cross_record" variant=cross "pkg=$cross" arch=arm64 ca=cc shim=1.3
check mismatch 1 fail
printf '%s\n' '- ingredients: the comparative fixture uses a different shim' >> "$w/repo/INGREDIENTS.md"
check recorded-mismatch 0 exempt-with-record
sh "$writer" "$cross_record" variant=cross "pkg=$native" arch=arm64 ca=cc shim=1.2
check wrong-package 1 fail
rm "$cross_record"
check missing-record 1 fail
cp "$w/baseline" "$cross_record"
if sh "$writer" "$cross_record" variant=cross broken-key-value > "$w/invalid" 2>&1;then
 echo 'FAIL: invalid later inputs must fail before writing any record'
 exit 1
fi
cmp -s "$cross_record" "$w/baseline"
if sh "$writer" "$cross_record" variant=cross ca=aa ca=cc > "$w/invalid" 2>&1;then
 echo 'FAIL: duplicate keys must be rejected before replacing the prior record'
 exit 1
fi
cmp -s "$cross_record" "$w/baseline"
printf 'ca=another-value\n' >> "$cross_record"
if GITHUB_REPOSITORY=Mavergreen/golang-126 sh "$scripts/artifact-facts.sh" "$w/dist" "$version" "$w/repo" > "$w/invalid-facts" 2>&1;then
 echo 'FAIL: a malformed shipped build record must not produce completed facts'
 exit 1
fi
grep -q 'invalid build-info record build-info-cross.txt' "$w/invalid-facts"
rm "$cross_record" "$w/dist/$cross"
check one-package 0 not-applicable
printf 'PASS: policy-variant-inputs\n'
