#!/bin/sh
# platform: host-agnostic
# spec: scripts/artifact-facts.sh -- measure actual multi-slice payload objects with the native Mach-O reader for slim-host decisions.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-fat-host.XXXXXX")
trap 'rm -rf "$w"' EXIT
export SOURCE_DATE_EPOCH=1700000000
version=1.2-mavericks.1
package=sdl3-$version.pkg
root=$w/root/usr/local/mavergreen/sdl3
mkdir -p "$root/bin" "$root/lib" "$w/dist" "$w/repo"
clang=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
LIPO=$clang/bin/llvm-lipo;OTOOL=$clang/bin/llvm-otool;NM=$clang/bin/llvm-nm;AR=$clang/bin/llvm-ar
export LIPO OTOOL NM AR
printf 'int fixture(void) { return 0; }\n' > "$w/fixture.c"
"$clang/bin/clang" --no-default-config -target x86_64-apple-macos10.9 -c "$w/fixture.c" -o "$w/x86_64.o"
"$clang/bin/clang" --no-default-config -target i386-apple-macos10.9 -c "$w/fixture.c" -o "$w/i386.o"
"$LIPO" -create "$w/x86_64.o" "$w/i386.o" -output "$w/fat32"
"$LIPO" -create -fat64 "$w/x86_64.o" "$w/i386.o" -output "$w/fat64"
cat > "$root/mavergreen.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>product</key><string>sdl3</string>
<key>identifier</key><string>dev.mavergreen.sdl3</string>
<key>version</key><string>1.2-mavericks.1</string>
</dict></plist>
PLIST
fail() { printf 'FAIL: %s\n' "$*" >&2;cat "$w/log" >&2;exit 1; }
measure() {
 kind=$1;want=$2
 rm -f "$w/dist/$package"
 sh "$here/scripts/build_component_pkg.sh" --root "$w/root" --identifier dev.mavergreen.sdl3 \
   --version "$version" --install-location / --out "$w/dist/$package" > "$w/log" 2>&1 || fail 'package the fixture'
 sh "$here/scripts/artifact-facts.sh" "$w/dist" "$version" "$w/repo" > "$w/facts" 2> "$w/log" || fail 'measure the package'
 grep -qxF "manifest-fat-host $package $want" "$w/facts" || {
   grep '^manifest-fat-host ' "$w/facts" >&2
   fail "$kind must measure manifest-fat-host=$want"
 }
}
cp "$w/fat32" "$root/bin/tool"
measure fat32 yes
cp "$w/fat64" "$root/bin/tool"
measure fat64 yes
mv "$root/bin/tool" "$root/lib/target-only"
cp "$w/x86_64.o" "$root/bin/tool"
printf '\312\376\272\276\000\000\000\064non-Mach-O fixture\n' > "$root/bin/Example.class"
measure thin-and-java no
printf 'PASS: policy-artifact-fat-host\n'
