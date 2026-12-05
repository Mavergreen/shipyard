#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/display-register.sh -- the package manifest and updater use their own display registers.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/display-register-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
stage=$w/stage
manifest=$stage/usr/local/mavergreen/shipyard/mavergreen.plist
info=$stage/Library/Application\ Support/Mavergreen/shipyard-updater.app/Contents/Info.plist
mkdir -p "$(dirname "$manifest")" "$(dirname "$info")"
cat > "$manifest" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>product</key><string>shipyard</string>
<key>identifier</key><string>dev.mavergreen.mavericks-shipyard</string>
<key>name</key><string>Mavericks Shipyard</string>
<key>version</key><string>1.0</string>
<key>appcast</key><string>https://github.com/Mavergreen/shipyard/releases/latest/download/shipyard.xml</string>
</dict></plist>
PLIST
cat > "$info" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Mavericks Shipyard</string>
<key>CFBundleDisplayName</key><string>Mavericks Shipyard</string>
</dict></plist>
PLIST
SOURCE_DATE_EPOCH=1700000000;export SOURCE_DATE_EPOCH
build() {
 sh "$here/scripts/build_component_pkg.sh" --root "$stage" \
  --identifier dev.mavergreen.mavericks-shipyard --install-location / --version 1.0 --out "$w/$1-component.pkg" > "$w/build"
 sh "$here/scripts/set_install_floor.sh" --identifier dev.mavergreen.mavericks-shipyard --title "$2" \
  --base-version 4.12.3 --component "$w/$1-component.pkg" --out "$w/$1.pkg" >> "$w/build"
}
run() {
 rc=0
 sh "$here/scripts/policy/display-register.sh" shipyard Shipyard "$w/$1.pkg" > "$w/result" 2> "$w/error" || rc=$?
 [ "$rc" = "$2" ] || { cat "$w/error";printf 'FAIL: %s returned %s, expected %s\n' "$1" "$rc" "$2";exit 1; }
}
build correct "Shipyard for Mavericks 1.0"
run correct 0
sh "$here/scripts/policy/format.sh" validate "$w/result"
[ "$(sh "$here/scripts/pkg_read.sh" title "$w/correct.pkg")" = 'Shipyard for Mavericks 1.0' ]
sh "$here/scripts/pkg_read.sh" expand "$w/correct.pkg" "$w/expanded"
awk '/<title>/ {print} {print}' "$w/expanded/Distribution" > "$w/duplicate-title"
cp "$w/duplicate-title" "$w/expanded/Distribution"
title_status=0
sh "$here/scripts/pkg_read.sh" title "$w/expanded" > "$w/title" 2> "$w/title-error" || title_status=$?
[ "$title_status" = 1 ] && [ ! -s "$w/title" ] || { cat "$w/title-error";exit 1; }
sed '/CFBundleDisplayName/s/Mavericks Shipyard/Shipyard for Mavericks/' "$info" > "$w/wrong"
cp "$w/wrong" "$info"
build wrong-display-name "Shipyard for Mavericks"
run wrong-display-name 1
grep -Fq 'CFBundleDisplayName' "$w/error"
sed '/CFBundleDisplayName/d' "$info" > "$w/no-display"
cp "$w/no-display" "$info"
build wrong-title "Mavericks Shipyard"
run wrong-title 1
grep -Fq 'package title' "$w/error"
printf 'PASS: policy-display-register\n'
