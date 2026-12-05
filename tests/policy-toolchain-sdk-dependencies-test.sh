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
 [ "$rc" = "$want" ] || { cat "$w/error";printf 'FAIL: got exit %s, expected %s\n' "$rc";exit 1; }
}
manifest '<key>requires</key><array><string>sdk10-9</string><string>sdk11-3&gt;=20261129.1</string></array>'
run 0 --manifest "$m"
mkdir -p "$w/tree/usr/local/mavergreen/clang22"
cp "$m" "$w/tree/usr/local/mavergreen/clang22/"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/tree" \
 --identifier dev.mavergreen.clang.clang22 --version 1.0 --install-location / --out "$w/good.pkg" > "$w/build"
run 0 --package "$w/good.pkg"
manifest '<key>requires</key><array><string>sdk10-9</string></array><key>requires-on-host</key><array><string>arm64:sdk11-3</string></array>'
run 1 --manifest "$m"
grep -Fq 'sdk11-3 for every host' "$w/error"
manifest '<key>requires</key><dict><key>0</key><string>sdk10-9</string><key>1</key><string>sdk11-3</string></dict>'
run 1 --manifest "$m"
manifest '<key>requires</key><array><string>sdk10-9</string><string>sdk11-30</string></array><key>other</key><dict><key>requires</key><array><string>sdk11-3</string></array></dict>'
run 1 --manifest "$m"
printf '%s\n' '<plist><dict><key>identifier</key>' > "$m"
run 2 --manifest "$m"
printf 'PASS: policy-toolchain-sdk-dependencies\n'
