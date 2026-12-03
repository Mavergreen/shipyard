#!/bin/sh
# platform: host-agnostic
# spec: scripts/pkg_read.sh -- export actual uniquely selected package manifest bytes for shared archive validation without reconstructing arrays or guessing payload locations.
set -eu
umask 022
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/pkg-manifest.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir -p "$w/payload/usr/local/mavergreen/widget"
cat > "$w/payload/usr/local/mavergreen/widget/mavergreen.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>name</key><string>Widget</string>
<key>requires</key><array><string>dependency&gt;=1.2</string></array>
</dict></plist>
PLIST
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/payload" --identifier dev.mavergreen.widget --version 1.2 --install-location / --out "$w/component.pkg" > "$w/package.log" 2>&1
rc=0
sh "$here/scripts/pkg_read.sh" manifest "$w/component.pkg" "$w/manifest.xml" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] && [ -f "$w/manifest.xml" ] && [ ! -s "$w/out" ] || { echo "FAIL: manifest export returned $rc";cat "$w/error";exit 1; }
cmp -s "$w/payload/usr/local/mavergreen/widget/mavergreen.plist" "$w/manifest.xml" || { echo 'FAIL: manifest export changed source bytes';exit 1; }
[ "$(sh "$here/scripts/pkg_read.sh" plist "$w/component.pkg" name)" = Widget ] || { echo 'FAIL: existing scalar output changed';exit 1; }
rc=0
sh "$here/scripts/pkg_read.sh" manifest "$w/component.pkg" "$w/manifest.xml" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] || { echo 'FAIL: manifest export overwrote output';exit 1; }
mkdir "$w/empty"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/empty" --identifier dev.mavergreen.empty --version 1.2 --install-location / --out "$w/empty.pkg" > "$w/package.log" 2>&1
rc=0
sh "$here/scripts/pkg_read.sh" manifest "$w/empty.pkg" "$w/missing.xml" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -e "$w/missing.xml" ] || { echo 'FAIL: missing manifest published output';exit 1; }
mkdir "$w/relocated"
cp "$w/manifest.xml" "$w/relocated/mavergreen.plist"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/relocated" --identifier dev.mavergreen.relocated --version 1.2 --install-location /usr/local/mavergreen/widget --out "$w/relocated.pkg" > "$w/package.log" 2>&1
sh "$here/scripts/pkg_read.sh" manifest "$w/relocated.pkg" "$w/relocated.xml" > "$w/out" 2> "$w/error"
cmp -s "$w/manifest.xml" "$w/relocated.xml" || { echo 'FAIL: manifest selection ignored component install-location';exit 1; }
mkdir -p "$w/payload/usr/local/mavergreen/other"
cp "$w/manifest.xml" "$w/payload/usr/local/mavergreen/other/mavergreen.plist"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/payload" --identifier dev.mavergreen.multiple --version 1.2 --install-location / --out "$w/multiple.pkg" > "$w/package.log" 2>&1
rc=0
sh "$here/scripts/pkg_read.sh" manifest "$w/multiple.pkg" "$w/ambiguous.xml" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -e "$w/ambiguous.xml" ] || { echo 'FAIL: ambiguous manifests selected by position';exit 1; }
rm "$w/payload/usr/local/mavergreen/other/mavergreen.plist" "$w/payload/usr/local/mavergreen/widget/mavergreen.plist"
ln -s "$w/manifest.xml" "$w/payload/usr/local/mavergreen/widget/mavergreen.plist"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/payload" --identifier dev.mavergreen.linked --version 1.2 --install-location / --out "$w/linked.pkg" > "$w/package.log" 2>&1
rc=0
sh "$here/scripts/pkg_read.sh" manifest "$w/linked.pkg" "$w/linked.xml" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ ! -e "$w/linked.xml" ] || { echo 'FAIL: manifest export followed payload link';exit 1; }
printf 'PASS: policy-pkg-manifest\n'
