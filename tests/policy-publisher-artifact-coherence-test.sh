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
# spec: scripts/policy/publisher-artifact-coherence.sh -- the legacy publisher matches a paired standalone's declared dependencies without an appcast.
rm "$dist/sdl3-$version.tar.gz" "$dist/bom.xml"
standalone_name=sdl3-$version-macos-x86_64.tar.gz
mkdir -p "$w/standalone/sdl3-$version/bin"
printf '#!/bin/sh\nexit 0\n' > "$w/standalone/sdl3-$version/bin/example"
chmod 755 "$w/standalone/sdl3-$version/bin/example"
tar -czf "$dist/$standalone_name" -C "$w/standalone" "sdl3-$version"
assemble_pair() {
 rm -f "$dist/$package" "$w/component.pkg"
 build "$version"
 mv "$dist/$package" "$w/component.pkg"
 sh "$here/scripts/set_install_floor.sh" --identifier dev.mavergreen.sdl3 --title SDL3 \
  --component "$w/component.pkg" --out "$dist/$package" > "$w/log" 2>&1 || fail 'assemble standalone product Distribution'
}
build_pair() {
 sh "$here/scripts/render-manifest.sh" --stage "$w/root" --product sdl3 --name SDL3 --version "$version" "$@"
 assemble_pair
}
cp "$dist/$notes" "$w/notes-without-archive"

# spec: scripts/policy/publisher-artifact-coherence.sh -- the selected registered Distribution requires its declared appcast.
build_pair --has-updater
run 1 'declares sdl3.xml but the selected uploads omit it'
(GITHUB_REPOSITORY=MAVERGREEN/SDL3;export GITHUB_REPOSITORY;run 1 'declares sdl3.xml but the selected uploads omit it') || exit 1
(GITHUB_REPOSITORY=Example/sdl3;export GITHUB_REPOSITORY;run 0 'unregistered caller Distribution preserves legacy admission') || exit 1
cp "$w/source/INGREDIENTS.md" "$w/source-ingredients"
printf '%s\n' '- feed:sdl3.xml: Review waived this exact feed for the fixture.' >> "$w/source/INGREDIENTS.md"
run 1 'declares sdl3.xml but the selected uploads omit it'
git -C "$w/source" add INGREDIENTS.md
git -C "$w/source" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm 'Review the explicit feed exception'
run 0 'committed scoped feed exception'
grep -Fq 'declared deviation (feed, sdl3.xml)' "$w/log" || fail 'feed exception reason is missing'
cp "$w/source-ingredients" "$w/source/INGREDIENTS.md"
git -C "$w/source" add INGREDIENTS.md
git -C "$w/source" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm 'End the fixture feed exception'
length=$(wc -c < "$dist/$package" | tr -d ' ')
feed "$url" "$version" "$dist/$notes" "$length"
run 0 'registered Distribution and the selected appcast'
# spec: scripts/policy/publisher-artifact-coherence.sh -- the named appcast must enclose a selected package that declares it.
cp "$dist/$package" "$dist/sdl3-alternate-$version.pkg"
feed "${url%/*}/sdl3-alternate-$version.pkg" "$version" "$dist/$notes" "$length"
run 0 'the appcast can enclose either matching declared package'
rm "$dist/sdl3-alternate-$version.pkg"
mkdir "$w/unrelated"
printf 'separate release attachment\n' > "$w/unrelated/readme"
sibling=sibling-$version.pkg
sh "$here/scripts/build_component_pkg.sh" --root "$w/unrelated" --identifier dev.example.sibling \
 --version "$version" --install-location / --out "$dist/$sibling" > "$w/log" 2>&1 || fail 'build unrelated sibling'
length=$(wc -c < "$dist/$sibling" | tr -d ' ')
feed "${url%/*}/$sibling" "$version" "$dist/$notes" "$length"
run 1 'sdl3.xml does not enclose a package that declares it'
printf '%s\n' '- enclosure:sdl3.xml: Review allows this exact feed to enclose a mirrored sibling.' >> "$w/source/INGREDIENTS.md"
run 1 'sdl3.xml does not enclose a package that declares it'
git -C "$w/source" add INGREDIENTS.md
git -C "$w/source" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm 'Review the scoped enclosure exception'
run 0 'committed enclosure exception'
grep -Fq 'declared deviation (enclosure, sdl3.xml)' "$w/log" || fail 'enclosure exception reason is missing'
cp "$w/source-ingredients" "$w/source/INGREDIENTS.md"
git -C "$w/source" add INGREDIENTS.md
git -C "$w/source" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm 'End the fixture enclosure exception'
build_pair
run 0 'undeclared feed preserves legacy enclosure admission'
rm "$dist/sdl3.xml" "$dist/$sibling"
run 0 'a manifest with no standalone requirements keeps accepting a body with no requirements'
build_pair --requires clang22
cat >> "$dist/$notes" <<NOTES

### Standalone archive
- \`$standalone_name\` unpacks anywhere and runs from there, with no installer and no root.
- Run \`sdl3-$version/bin/example\`.
- It requires \`clang22\`.
- It has no updater: install the pkg, or download a newer archive, to update.
NOTES
cp "$dist/$notes" "$w/generated-standalone-notes"
run 0 'the paired requirements pass without a feed'
sed '/^- It requires /d' "$w/generated-standalone-notes" > "$dist/$notes"
run 1 'must name the packaged requirements'
length=$(wc -c < "$dist/$package" | tr -d ' ')
feed "$url" "$version" "$dist/$notes" "$length"
run 1 'must name the packaged requirements'
rm "$dist/sdl3.xml"
sed 's/It requires .*/It requires clang22./' "$w/generated-standalone-notes" > "$dist/$notes"
run 1 'must name the packaged requirements'
awk '/^- It requires / {print} {print}' "$w/generated-standalone-notes" > "$dist/$notes"
run 1 'must name the packaged requirements'
cp "$w/notes-without-archive" "$dist/$notes"
run 1 'must name a selected standalone archive'
sed 's/macos-x86_64.tar.gz/macos-arm64.tar.gz/' "$w/generated-standalone-notes" > "$dist/$notes"
run 1 'must name a selected standalone archive'
cp "$w/generated-standalone-notes" "$dist/$notes"
manifest=$w/root/usr/local/mavergreen/sdl3/mavergreen.plist
sed 's|<string>clang22</string>|<string>../clang22</string>|' "$manifest" > "$w/malformed.plist"
cp "$manifest" "$w/original.plist"
cp "$w/malformed.plist" "$manifest"
assemble_pair
run 1 'cannot measure standalone requirements'
sed 's|<string>dev.mavergreen.sdl3</string>|<string>dev.mavergreen.other</string>|' "$w/original.plist" > "$manifest"
assemble_pair
run 1 'paired manifest identifier does not match'
# spec: scripts/policy/publisher-artifact-coherence.sh -- a legacy Distribution can carry independently registered manifests.
(
 GITHUB_REPOSITORY=Mavergreen/golang-126; export GITHUB_REPOSITORY
 dist=$w/multi-dist
 package=golang-$version.pkg
 mkdir "$dist"
 cp "$w/notes-without-archive" "$dist/$notes"
 sh "$here/scripts/build-base-component.sh" --out "$w/base.pkg" > "$w/log" 2>&1 || fail 'build shared base'
 for product in go126 go126-cross;do
  set --
  if [ "$product" = go126 ];then set -- --has-updater;fi
  sh "$here/scripts/render-manifest.sh" --stage "$w/$product" --product "$product" \
   --name "$product" --version "$version" "$@"
  sh "$here/scripts/build_component_pkg.sh" --root "$w/$product" \
   --identifier "dev.mavergreen.golang.$product" --version "$version" --install-location / \
   --out "$w/$product.pkg" > "$w/log" 2>&1 || fail 'build registered Go component'
 done
 cat > "$w/multi.xml" <<DISTRIBUTION
<installer-gui-script minSpecVersion="1">
  <title>Go</title>
  <choices-outline>
    <line choice="base"/><line choice="go126"/><line choice="go126-cross"/>
  </choices-outline>
  <choice id="base"><pkg-ref id="dev.mavergreen.base"/></choice>
  <choice id="go126"><pkg-ref id="dev.mavergreen.golang.go126"/></choice>
  <choice id="go126-cross"><pkg-ref id="dev.mavergreen.golang.go126-cross"/></choice>
  <pkg-ref id="dev.mavergreen.base" version="1.0">#base.pkg</pkg-ref>
  <pkg-ref id="dev.mavergreen.golang.go126" version="$version">#go126.pkg</pkg-ref>
  <pkg-ref id="dev.mavergreen.golang.go126-cross" version="$version">#go126-cross.pkg</pkg-ref>
</installer-gui-script>
DISTRIBUTION
 reader=$(sh "$here/scripts/fetch_stevedore.sh")
 "$reader" product --distribution "$w/multi.xml" --package "$w/base.pkg" --package "$w/go126.pkg" \
  --package "$w/go126-cross.pkg" --mtime "$SOURCE_DATE_EPOCH" --out "$dist/$package" > "$w/log" 2>&1 ||
  fail 'assemble the legacy multi-product Distribution'
 url=https://github.com/Mavergreen/golang-126/releases/download/$tag/$package
 length=$(wc -c < "$dist/$package" | tr -d ' ')
 sh "$here/scripts/gen_appcast.sh" Go "$version" "$url" 10.9.5 "$dist/$notes" \
  "sparkle:edSignature=\"fixture\" length=\"$length\"" > "$dist/go126.xml"
 run 0 'selected Go feed with a second manifest that has no feed'
 grep -qxF "$dist/go126.xml" "$GITHUB_OUTPUT" || fail 'selected Go feed was not offered'
 rm "$dist/go126.xml"
 run 1 'declares go126.xml but the selected uploads omit it'
) || exit 1
printf 'PASS: policy-publisher-artifact-coherence\n'
