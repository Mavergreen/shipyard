#!/bin/sh
# platform: host-agnostic
# spec: scripts/artifact-facts.sh -- package paths come from the shared component parser and validated complete installed volume, including multiline install locations and rejection of unowned payloads.
set -eu
umask 022
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
facts_reader=${ARTIFACT_FACTS_READER:-$here/scripts/artifact-facts.sh}
w=$(mktemp -d "${TMPDIR:-/tmp}/package-layout.XXXXXX")
trap 'find "$w" -type d -exec chmod u+rwx {} +;rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
mkdir -p "$w/payload/bin" "$w/dist"
cat > "$w/payload/mavergreen.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>product</key><string>sdl3</string>
<key>identifier</key><string>dev.mavergreen.sdl3</string>
<key>version</key><string>1.2-mavericks.1</string>
</dict></plist>
PLIST
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$here/scripts/fetch_sdk.sh")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;AR=$cl/bin/llvm-ar;STRINGS=$cl/bin/llvm-strings
export NM LIPO OTOOL AR STRINGS
printf 'int main(void){return 42;}\n' > "$w/main.c"
"$cl/bin/clang" --no-default-config -w -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -isysroot "$sdk" "$w/main.c" -o "$w/payload/bin/target"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/payload" --identifier dev.mavergreen.sdl3 --version 1.2-mavericks.1 --install-location /usr/local/mavergreen/sdl3 --out "$w/component.pkg" > "$w/build.log" 2>&1
sh "$here/scripts/pkg_read.sh" expand "$w/component.pkg" "$w/expanded"
awk '{gsub(/ install-location=/,"\n install-location=");print}' "$w/expanded/PackageInfo" > "$w/PackageInfo"
cp "$w/PackageInfo" "$w/expanded/PackageInfo"
sd=$(sh "$here/scripts/fetch_stevedore.sh")
asset=sdl3-1.2-mavericks.1.pkg
"$sd" xar --mtime 1700000000 --out "$w/dist/$asset" zlib PackageInfo "$w/expanded/PackageInfo" zlib Bom "$w/expanded/Bom" none Payload "$w/expanded/Payload" > "$w/repack.log" 2>&1
rc=0
sh "$facts_reader" "$w/dist" 1.2-mavericks.1 "$r" > "$w/facts" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: genuine multiline component producer returned $rc";cat "$w/error";exit 1; }
failures=0
awk -v asset="$asset" '$1=="macho" && $2==asset && $3=="usr/local/mavergreen/sdl3/bin/target" && $4=="x86_64" {n++} END{exit n!=1}' "$w/facts" || { echo 'FAIL: actual installed Mach-O path lost component location';failures=1; }
awk -v asset="$asset" '$1=="installs" && $2==asset && $3=="usr/local/mavergreen/sdl3/mavergreen.plist" {n++} END{exit n!=1}' "$w/facts" || { echo 'FAIL: actual installed manifest path lost component location';failures=1; }
"$sd" xar --mtime 1700000000 --out "$w/orphan.pkg" zlib PackageInfo "$w/expanded/PackageInfo" zlib Bom "$w/expanded/Bom" none Payload "$w/expanded/Payload" none orphan.pkg/Payload "$w/expanded/Payload" > "$w/repack.log" 2>&1
cp "$w/orphan.pkg" "$w/dist/$asset"
rc=0
sh "$facts_reader" "$w/dist" 1.2-mavericks.1 "$r" > "$w/orphan-facts" 2> "$w/error" || rc=$?
if [ "$rc" != 1 ] || grep -qx end-of-facts "$w/orphan-facts";then echo "FAIL: unregistered Payload completed package facts ($rc)";failures=1;fi
mkdir "$w/executable" "$w/resources"
cp -p "$w/payload/bin/target" "$w/executable/target"
cat > "$w/resources/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>org.libsdl.split-fixture</string></dict></plist>
PLIST
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/executable" --identifier dev.mavergreen.sdl3.executable --version 1.2-mavericks.1 --install-location /Applications/Split.app/Contents/MacOS --out "$w/executable.pkg" > "$w/build.log" 2>&1
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/resources" --identifier dev.mavergreen.sdl3.resources --version 1.2-mavericks.1 --install-location /Applications/Split.app/Contents --out "$w/resources.pkg" > "$w/build.log" 2>&1
cat > "$w/Distribution" <<'DISTRIBUTION'
<installer-gui-script minSpecVersion="1"><options hostArchitectures="x86_64"/>
<allowed-os-versions><os-version min="10.9.5"/></allowed-os-versions>
<choices-outline><line choice="dev.mavergreen.sdl3"/><line choice="dev.mavergreen.sdl3.executable"/><line choice="dev.mavergreen.sdl3.resources"/></choices-outline>
<choice id="dev.mavergreen.sdl3"><pkg-ref id="dev.mavergreen.sdl3"/></choice>
<choice id="dev.mavergreen.sdl3.executable"><pkg-ref id="dev.mavergreen.sdl3.executable"/></choice>
<choice id="dev.mavergreen.sdl3.resources"><pkg-ref id="dev.mavergreen.sdl3.resources"/></choice>
<pkg-ref id="dev.mavergreen.sdl3" version="1.2-mavericks.1">#component.pkg</pkg-ref>
<pkg-ref id="dev.mavergreen.sdl3.executable" version="1.2-mavericks.1">#executable.pkg</pkg-ref>
<pkg-ref id="dev.mavergreen.sdl3.resources" version="1.2-mavericks.1">#resources.pkg</pkg-ref>
</installer-gui-script>
DISTRIBUTION
rm "$w/dist/$asset"
"$sd" product --distribution "$w/Distribution" --package "$w/component.pkg" --package "$w/executable.pkg" --package "$w/resources.pkg" --mtime 1700000000 --out "$w/dist/$asset" > "$w/repack.log" 2>&1 || { echo 'FAIL: split-bundle package fixture construction';cat "$w/repack.log";exit 1; }
rc=0
sh "$facts_reader" "$w/dist" 1.2-mavericks.1 "$r" > "$w/split-facts" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: genuine split bundle producer returned $rc";cat "$w/error";exit 1; }
awk -v asset="$asset" '$1=="bundle" && $2==asset && $3=="Applications/Split.app" && $4=="org.libsdl.split-fixture" {n++} END{exit n!=1}' "$w/split-facts" || { echo 'FAIL: bundle composed by distinct component locations was omitted';failures=1; }
# spec: scripts/policy/explain/compat-floor.md -- the existence of Distribution makes an installer floor mandatory, even alongside an appcast.
sed '/<allowed-os-versions>/d' "$w/Distribution" > "$w/NoFloorDistribution"
rm "$w/dist/$asset"
"$sd" product --distribution "$w/NoFloorDistribution" --package "$w/component.pkg" --package "$w/executable.pkg" --package "$w/resources.pkg" --mtime 1700000000 --out "$w/dist/$asset" > "$w/repack.log" 2>&1 || { cat "$w/repack.log";exit 1; }
sh "$facts_reader" "$w/dist" 1.2-mavericks.1 "$r" > "$w/no-floor.facts"
awk -v asset="$asset" '$1=="pkg" && $2==asset && $4=="missing" {n++} END{exit n!=1}' "$w/no-floor.facts" ||
 { echo 'FAIL: product archive with no installer floor was measured as a bare component';failures=1; }
[ "$failures" = 0 ] || exit 1
printf 'PASS: policy-artifact-package-layout\n'
