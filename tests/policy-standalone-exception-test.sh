#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- a no-standalone reason covers only its product and conflicts with an actual archive.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/standalone-exception.XXXXXX")
trap 'rm -rf "$w"' EXIT
cp -R "$here/scripts" "$w/scripts"
scripts=$w/scripts
version=1.2-mavericks.1
pkg=sdl3-$version.pkg
mkdir -p "$w/dist" "$w/repo" "$w/root/usr/local/mavergreen/sdl3/share"
printf 'fixture documentation\n' > "$w/root/usr/local/mavergreen/sdl3/share/readme"
sh "$scripts/stage_product.sh" --stage "$w/root" --product sdl3 --name Fixture --version "$version" --scripts-out "$w/installer-scripts"
SOURCE_DATE_EPOCH=1700000000 sh "$scripts/build_component_pkg.sh" --root "$w/root" \
 --identifier dev.mavergreen.sdl3 --version "$version" --install-location / --out "$w/component.pkg"
SOURCE_DATE_EPOCH=1700000000 sh "$scripts/set_install_floor.sh" --base-version 1.0.0 \
 --identifier dev.mavergreen.sdl3 --title Fixture --component "$w/component.pkg" \
 --out "$w/dist/$pkg" --host-arch x86_64
archive() {
 short=$1;top=$short-$version
 mkdir -p "$w/$top"
 printf 'fixture documentation\n' > "$w/$top/README"
 tar -czf "$w/dist/$top-macos-x86_64.tar.gz" -C "$w" "$top"
}
check() {
 name=$1;want_status=$2;want_verdict=$3
 GITHUB_REPOSITORY=Mavergreen/sdl3 sh "$scripts/artifact-facts.sh" "$w/dist" "$version" "$w/repo" > "$w/$name.facts"
 status=0
 sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/$name.tsv" < "$w/$name.facts" > "$w/log" 2>&1 || status=$?
 [ "$status" = "$want_status" ] || { echo "FAIL: $name exit $status, expected $want_status";cat "$w/log";exit 1; }
 awk -F '\t' -v want="$want_verdict" '$1=="result" && $2=="standalone-exception" && $3==want {n++} END{exit n!=1}' "$w/$name.tsv" ||
  { echo "FAIL: $name omitted standalone-exception $want_verdict";cat "$w/$name.tsv";exit 1; }
}
required() {
 awk -F '\t' -v want="$1" '$1=="result" && $2=="standalone-required" && $3==want {n++} END{exit n!=1}' "$w/$name.tsv" ||
  { echo "FAIL: $name omitted standalone-required $1";cat "$w/$name.tsv";exit 1; }
}
check missing-companion 1 not-applicable
required fail
printf 'standalone sdl3 sdl3\n' > "$scripts/conventions-grandfathered"
check grandfathered 0 not-applicable
required exempt-with-record
archive sdl3
check adopted-with-stale-record 1 not-applicable
required fail
grep -q 'remove its standalone sdl3 sdl3 grandfathered line' "$w/log"
rm -f "$scripts/conventions-grandfathered"
check adopted 0 not-applicable
required pass
rm -f "$w/dist/sdl3-$version-macos-x86_64.tar.gz"
printf '## Conformance deviations\n- no-standalone:sdl[0-9]: the fixture only installs data\n' > "$w/repo/INGREDIENTS.md"
check package-scope 0 exempt-with-record
required exempt-with-record
archive unrelated
check unrelated-archive 0 exempt-with-record
archive sdl3
check conflict 1 fail
mv "$w/dist/$pkg" "$w/$pkg"
check archive-only-conflict 1 fail
rm -f "$w/dist/sdl3-$version-macos-x86_64.tar.gz"
check unmatched 0 not-applicable
mv "$w/$pkg" "$w/dist/$pkg"
rm -f "$w/dist/unrelated-$version-macos-x86_64.tar.gz"
printf '## Conformance deviations\n- no-standalone: all shipped products only install operating-system data\n' > "$w/repo/INGREDIENTS.md"
check bare 0 exempt-with-record
printf '## Conformance deviations\n- no-standalone:usr/local/widget: unintended path scope\n' > "$w/repo/INGREDIENTS.md"
if sh "$scripts/deviations.sh" "$w/repo" > "$w/parser" 2>&1;then
 echo 'FAIL: a package path is not a product scope'
 exit 1
fi
grep -q 'must scope a product short name' "$w/parser"
printf 'PASS: policy-standalone-exception\n'
