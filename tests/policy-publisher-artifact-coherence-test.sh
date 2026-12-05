#!/bin/sh
# platform: host-agnostic
# spec: scripts/prepare-release-assets.sh -- compare the actual package, feed, package byte length, release tag and release body before exposing upload paths.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/publisher-coherence.XXXXXX")
trap 'rm -rf "$w"' EXIT
export SOURCE_DATE_EPOCH=1700000000
export GITHUB_REPOSITORY=Mavergreen/sdl3
export GITHUB_OUTPUT=$w/upload-paths
dist=$w/dist
mkdir -p "$w/root/usr/local/mavergreen/sdl3" "$dist" "$w/source"
git -C "$w/source" init -q
printf 'fixture contents\n' > "$w/root/usr/local/mavergreen/sdl3/readme"
version=1.2-mavericks.1
tag=v$version
package=sdl3-$version.pkg
notes=1.2.md
cat > "$dist/$notes" <<'NOTES'
## SDL3 1.2-mavericks.1

### What changed

- Complete the package release.
NOTES
sed 's/Complete/Review/' "$dist/$notes" > "$w/other-notes"
fail() { printf 'FAIL: %s\n' "$*" >&2;cat "$w/log" >&2;exit 1; }
build() {
 sh "$here/scripts/build_component_pkg.sh" --root "$w/root" --identifier dev.mavergreen.sdl3 \
  --version "$1" --install-location / --out "$dist/$package" > "$w/log" 2>&1 || fail 'build release package'
}
feed() {
 sh "$here/scripts/gen_appcast.sh" SDL3 "$2" "$1" 10.9.5 "$3" \
  "sparkle:edSignature=\"fixture\" length=\"$4\"" > "$dist/sdl3.xml"
}
run() {
 want=$1;check=$2;checksums=${3:-true};status=0
 : > "$GITHUB_OUTPUT"
 sh "$here/scripts/prepare-release-assets.sh" "$w/source" "$dist" "$notes" "$tag" required "$checksums" \
  > "$w/log" 2>&1 || status=$?
 [ "$want" = "$status" ] || fail "$check returned $status, expected $want"
 if [ "$want" = 1 ];then
  [ ! -s "$GITHUB_OUTPUT" ] || fail "$check prepared upload paths"
  grep -Fq "$check" "$w/log" || fail "$check diagnostic is missing"
 fi
}
build "$version"
length=$(wc -c < "$dist/$package" | tr -d ' ')
url=https://github.com/Mavergreen/sdl3/releases/download/$tag/$package
printf '<metadata/>\n' > "$dist/sdl3.xml"
run 1 'cannot measure the appcast sdl3.xml'
feed "https://github.com/Mavergreen/sdl3/releases/download/$version/$package" "$version" "$dist/$notes" "$length"
run 1 'enclosure URL'
feed "$url" "$version" "$w/other-notes" "$length"
run 1 'release body'
feed "$url" "$version" "$dist/$notes" "$((length+1))"
run 1 'enclosure length'
feed "$url" 1.2-mavericks.2 "$dist/$notes" "$length"
run 1 'appcast version' false
feed "${url%/*}/missing.pkg" "$version" "$dist/$notes" "$length"
run 1 'not a selected upload'
feed "$url" "$version" "$dist/$notes" "$length"
(export PUBLISHER_RELEASE_PLAN="$w/no-plan";run 1 'final producer context is incomplete')
[ "$?" -eq 0 ] || exit 1
run 0 'coherent package and feed'
(cd "$dist" && shasum -a 256 -c SHA256SUMS) || fail 'checksums bind the measured package and feed'
grep -qxF "$dist/$package" "$GITHUB_OUTPUT" && grep -qxF "$dist/sdl3.xml" "$GITHUB_OUTPUT" || fail 'only measured paths are offered'
rm "$dist/sdl3.xml" "$dist/$package"
build 1.2-mavericks.2
run 1 'package version'
mirrored=$dist/upstream-swift-1.2.pkg
mv "$dist/$package" "$mirrored"
printf '## Conformance deviations\n\n- version:upstream-swift-*.pkg: Mirrors the published upstream installer bytes.\n' > "$w/source/INGREDIENTS.md"
run 1 'package version'
git -C "$w/source" add INGREDIENTS.md
git -C "$w/source" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm 'Declare the mirrored installer'
run 0 'committed scoped mirrored installer'
grep -Fq 'declared deviation (version, upstream-swift-1.2.pkg)' "$w/log" || fail 'mirror reason is missing'
mv "$mirrored" "$dist/$package"
run 1 'package version'
rm "$dist/$package"
build "$version"
run 0 'flat package with no updater feed'
mv "$dist/$package" "$w/component.pkg"
sh "$here/scripts/set_install_floor.sh" --identifier dev.mavergreen.sdl3 --title SDL3 \
 --component "$w/component.pkg" --out "$dist/$package" > "$w/log" 2>&1 || fail 'assemble product distribution'
run 0 'product Distribution with no updater feed'
rm "$dist/$package"
tar -czf "$dist/sdl3-$version.tar.gz" -C "$w/root" usr
printf '<metadata><enclosure>ordinary XML data</enclosure></metadata>\n' > "$dist/bom.xml"
run 0 'archive and metadata with no updater feed'
printf 'PASS: policy-publisher-artifact-coherence\n'
