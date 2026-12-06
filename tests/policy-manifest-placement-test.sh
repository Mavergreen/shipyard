#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- production manifests belong to components installed at / while generic package readers resolve all declared locations.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/manifest-placement.XXXXXX")
trap 'rm -rf "$w"' EXIT
v=1.2-mavericks.1
asset=sdl3-$v.pkg
mkdir -p "$w/dist" "$w/repo" "$w/relocated/share" "$w/root/usr/local/mavergreen"
cat > "$w/relocated/mavergreen.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>product</key><string>sdl3</string>
<key>identifier</key><string>dev.mavergreen.sdl3</string>
<key>version</key><string>1.2-mavericks.1</string>
</dict></plist>
PLIST
printf 'fixture documentation\n' > "$w/relocated/share/readme"
cp -R "$w/relocated" "$w/root/usr/local/mavergreen/sdl3"
printf '# Fixture\n\n## Conformance deviations\n\n- no-standalone:sdl3: The fixture only installs documentation\n' > "$w/repo/INGREDIENTS.md"
package() {
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$1" \
  --identifier dev.mavergreen.sdl3 --version "$v" --install-location "$2" --out "$w/component.pkg" > "$w/package-log" 2>&1 ||
  { cat "$w/package-log";exit 1; }
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/set_install_floor.sh" --base-version 1.0.0 \
  --identifier dev.mavergreen.sdl3 --title SDL3 --component "$w/component.pkg" \
  --out "$w/dist/$asset" --host-arch x86_64 >> "$w/package-log" 2>&1 ||
  { cat "$w/package-log";exit 1; }
}
observe() {
 suffix=$1;want=$2;verdict=$3
 GITHUB_REPOSITORY=Mavergreen/sdl3 sh "$here/scripts/artifact-facts.sh" "$w/dist" "$v" "$w/repo" > "$w/$suffix.facts"
 grep -qx "manifest $asset sdl3 dev.mavergreen.sdl3 sdl3" "$w/$suffix.facts"
 rc=0
 sh "$here/scripts/check-artifact-conformance.sh" --identity-observations "$w/$suffix.report" \
  < "$w/$suffix.facts" > "$w/$suffix.log" 2>&1 || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $suffix conformance exit $rc, expected $want";cat "$w/$suffix.log";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$suffix.report"
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="manifest" && $3==want {n++} END{exit n!=1}' "$w/$suffix.report" ||
  { echo "FAIL: $suffix report omitted manifest verdict $verdict";cat "$w/$suffix.report";exit 1; }
}
# spec: scripts/check-artifact-conformance.sh -- ordinary package conformance enforces the measured location without requesting an identity report.
ordinary() {
 suffix=$1;want=$2
 rc=0
 sh "$here/scripts/check-artifact-conformance.sh" < "$w/$suffix.facts" > "$w/$suffix.default.log" 2>&1 || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $suffix ordinary conformance exit $rc, expected $want";cat "$w/$suffix.default.log";exit 1; }
}
package "$w/root" /
observe root 0 pass
ordinary root 0
grep -qx 'manifest-origins-complete' "$w/root.facts"
awk '$1!="manifest-origin" && $1!="manifest-origins-complete"' "$w/root.facts" > "$w/legacy.facts"
ordinary legacy 0
awk '$0=="manifest-origins-complete" {print} {print}' "$w/root.facts" > "$w/duplicate-marker.facts"
ordinary duplicate-marker 2
awk '$1!="manifest-origin" {print}' "$w/root.facts" > "$w/omitted-origin.facts"
rc=0
sh "$here/scripts/check-artifact-conformance.sh" --identity-observations "$w/omitted-origin.report" \
 < "$w/omitted-origin.facts" > "$w/omitted-origin.log" 2>&1 || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/omitted-origin.report" ] ||
 { echo 'FAIL: unavailable manifest origin produced a completed verdict';exit 1; }

# spec: scripts/check-artifact-conformance.sh -- an installed part cannot carry the primary product's manifest.
mkdir -p "$w/main/usr/local/mavergreen/sdl3/share"
printf 'main documentation\n' > "$w/main/usr/local/mavergreen/sdl3/share/main"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/main" \
 --identifier dev.mavergreen.sdl3 --version "$v" --install-location / --out "$w/main.pkg"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/root" \
 --identifier dev.mavergreen.sdl3.part-2 --version "$v" --install-location / --out "$w/part.pkg"
rm -f "$w/dist/$asset"
rc=0
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/set_install_floor.sh" --base-version 1.0.0 \
 --identifier dev.mavergreen.sdl3 --title SDL3 --component "$w/main.pkg" --component "$w/part.pkg" \
 --out "$w/dist/$asset" --host-arch x86_64 > "$w/package-log" 2>&1 || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/dist/$asset" ] &&
 grep -q 'multipart package has an invalid installed namespace' "$w/package-log" ||
 { cat "$w/package-log";echo 'FAIL: the product writer must refuse the changed manifest owner';exit 1; }

# spec: scripts/check-artifact-conformance.sh -- independently inspect an invalid archive from a lower-level writer.
SD=$(sh "$here/scripts/fetch_stevedore.sh")
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build-base-component.sh" --version 1.0.0 --out "$w/mavergreen-base.pkg" > "$w/package-log" 2>&1 ||
 { cat "$w/package-log";exit 1; }
cat > "$w/distribution.xml" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<installer-gui-script minSpecVersion="2">
  <title>SDL3</title>
  <options hostArchitectures="x86_64"/>
  <volume-check><allowed-os-versions><os-version min="10.9.5"/></allowed-os-versions></volume-check>
  <choices-outline><line choice="base"/><line choice="main"/><line choice="part"/></choices-outline>
  <choice id="base"><pkg-ref id="dev.mavergreen.base"/></choice>
  <choice id="main"><pkg-ref id="dev.mavergreen.sdl3"/></choice>
  <choice id="part"><pkg-ref id="dev.mavergreen.sdl3.part-2"/></choice>
  <pkg-ref id="dev.mavergreen.base" version="1.0.0">mavergreen-base.pkg</pkg-ref>
  <pkg-ref id="dev.mavergreen.sdl3" version="$v">main.pkg</pkg-ref>
  <pkg-ref id="dev.mavergreen.sdl3.part-2" version="$v">part.pkg</pkg-ref>
</installer-gui-script>
PLIST
"$SD" product --distribution "$w/distribution.xml" --package "$w/mavergreen-base.pkg" --package "$w/main.pkg" \
 --package "$w/part.pkg" --out "$w/dist/$asset" --mtime 1700000000 >> "$w/package-log" 2>&1 ||
 { cat "$w/package-log";exit 1; }
observe multipart 1 fail
grep -qF "manifest is owned by dev.mavergreen.sdl3.part-2, expected dev.mavergreen.sdl3" "$w/multipart.log"

rm -f "$w/component.pkg" "$w/dist/$asset"
package "$w/relocated" /usr/local/mavergreen/sdl3
[ "$(sh "$here/scripts/pkg_read.sh" plist "$w/dist/$asset" product)" = sdl3 ] ||
 { echo 'FAIL: generic reader lost the relocated manifest';exit 1; }
observe relocated 1 fail
ordinary relocated 1
grep -Fq 'its component must install at /' "$w/relocated.default.log"
awk '$1!="manifest-origins-complete"' "$w/relocated.facts" > "$w/relocated-unmarked.facts"
ordinary relocated-unmarked 1
printf '%s\n' "- manifest:$asset: This exact fixture keeps a vendor component's install location" >> "$w/repo/INGREDIENTS.md"
observe scoped 0 exempt-with-record
ordinary scoped 0
grep -Fq "manifest: DECLARED DEVIATION ($asset)" "$w/scoped.default.log"
ordinary omitted-origin 2
grep -Fq 'complete installed manifest origin facts are required' "$w/omitted-origin.default.log"
printf 'PASS: policy-manifest-placement\n'
