#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/toolchain-sdk-dependencies.sh -- require both SDKs in the actual, unqualified dependency array.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/toolchain-sdk-dependencies-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
check=$here/scripts/policy/toolchain-sdk-dependencies.sh
m=$w/mavergreen.plist
manifest() {
 cat > "$m" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>product</key><string>clang22</string>
<key>identifier</key><string>dev.mavergreen.clang.clang22</string>
$1
</dict></plist>
PLIST
}
run() {
 want=$1;shift
 rc=0
 sh "$check" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/error";printf 'FAIL: got exit %s, expected %s\n' "$rc" "$want";exit 1; }
}
manifest '<key>requires</key><array><string>sdk10-9</string><string>sdk11-3&gt;=20261129.1</string></array>'
run 0 --manifest "$m"

# spec: scripts/install-products.sh -- compare installed SDK manifests with declared floors and require the materialized SDK settings at the provisioner's path.
prefix=$w/installed
mkdir -p "$prefix/clang22" "$prefix/sdk10-9/SDKs/MacOSX10.9.sdk" "$prefix/sdk11-3/SDKs/MacOSX11.3.sdk"
cp "$m" "$prefix/clang22/mavergreen.plist"
sdk() {
  cat > "$prefix/$1/mavergreen.plist" <<PLIST
<plist version="1.0"><dict>
<key>product</key><string>$1</string>
<key>identifier</key><string>$2</string>
<key>version</key><string>$3</string>
</dict></plist>
PLIST
}
sdk sdk10-9 dev.mavergreen.longboat.sdk10-9 20261129.1
sdk sdk11-3 dev.mavergreen.longboat.sdk11-3 20261129.1
printf '%s\n' '{"CanonicalName":"macosx10.9","Version":"10.9"}' > "$prefix/sdk10-9/SDKs/MacOSX10.9.sdk/SDKSettings.json"
settings=$prefix/sdk11-3/SDKs/MacOSX11.3.sdk/SDKSettings.json
printf '%s\n' '{"CanonicalName":"macosx11.3","Version":"11.3"}' > "$settings"
run 0 --installed-prefix "$prefix"
run 0 --report --installed-prefix "$prefix"
sh "$here/scripts/policy/format.sh" validate "$w/out"
awk -F '\t' '
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="identity" && $2=="measurement" && $3=="installed-prefix" {mode++}
 $1=="identity" && $2=="sdk11-3-settings-sha256" && length($3)==64 {settings++}
 $1=="result" && $2=="toolchain-sdk-both" && $3=="pass" {verdict++}
 END{exit !(authority==1 && mode==1 && settings==1 && verdict==1)}
' "$w/out"
sdk sdk11-3 dev.mavergreen.longboat.sdk11-3 20261128.2
run 1 --installed-prefix "$prefix"
grep -Fq 'below required 20261129.1' "$w/error"
sdk sdk11-3 dev.mavergreen.longboat.sdk113 20261129.1
run 1 --installed-prefix "$prefix"
grep -Fq 'does not match its registry entry' "$w/error"
sdk sdk11-3 dev.mavergreen.longboat.sdk11-3 20261129.1
mv "$settings" "$w/settings"
run 1 --installed-prefix "$prefix"
grep -Fq 'SDKSettings.json is missing' "$w/error"
cp "$prefix/sdk10-9/SDKs/MacOSX10.9.sdk/SDKSettings.json" "$settings"
run 1 --installed-prefix "$prefix"
grep -Fq 'does not identify macosx11.3' "$w/error"
mv "$w/settings" "$settings"
run 0 --installed-prefix "$prefix"
mkdir -p "$w/tree/usr/local/mavergreen/clang22"
cp "$m" "$w/tree/usr/local/mavergreen/clang22/"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/tree" \
 --identifier dev.mavergreen.clang.clang22 --version 1.0 --install-location / --out "$w/good.pkg" > "$w/build"
run 0 --package "$w/good.pkg"
run 0 --report --package "$w/good.pkg"
sh "$here/scripts/policy/format.sh" validate "$w/out"
packaged_sha=$(shasum -a 256 < "$w/good.pkg")
grep -Fxq "$(printf 'identity\tpackage-sha256\t%s' "${packaged_sha%% *}")" "$w/out"
manifest '<key>requires</key><array><string>sdk10-9</string></array><key>requires-on-host</key><array><string>arm64:sdk11-3</string></array>'
run 1 --manifest "$m"
grep -Fq 'sdk11-3 for every host' "$w/error"
run 1 --report --manifest "$m"
sh "$here/scripts/policy/format.sh" validate "$w/out"
grep -Fq "$(printf 'result\ttoolchain-sdk-both\tfail\tclang22')" "$w/out"
manifest '<key>requires</key><dict><key>0</key><string>sdk10-9</string><key>1</key><string>sdk11-3</string></dict>'
run 1 --manifest "$m"
manifest '<key>requires</key><array><string>sdk10-9</string><string>sdk11-30</string></array><key>other</key><dict><key>requires</key><array><string>sdk11-3</string></array></dict>'
run 1 --manifest "$m"
manifest '<key>requires</key><array><string>sdk10-9</string><string>sdk11-3</string><string>sdk11-3&gt;=20261129.1</string></array>'
run 1 --manifest "$m"
grep -Fq 'exactly one sdk11-3' "$w/error"
manifest '<key>requires</key><array><string>sdk10-9</string><string>sdk11-3&gt;=20261129.1-rc1</string></array>'
run 1 --manifest "$m"
grep -Fq 'sdk11-3 declares an unorderable minimum' "$w/error"
printf '%s\n' '<plist><dict><key>identifier</key>' > "$m"
run 2 --manifest "$m"
run 2 --report --manifest "$m"
sh "$here/scripts/policy/format.sh" validate "$w/out"
grep -Fq "$(printf 'result\ttoolchain-sdk-both\tblocked\tclang22')" "$w/out"
printf 'PASS: policy-toolchain-sdk-dependencies\n'
