#!/bin/sh
# platform: host-agnostic
# spec: MavericksSparkle.cmake and scripts/gen_appcast.sh -- both producers place the same comparison key and display version in their real output templates.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/sparkle-comparison.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat > "$w/plist.cmake" <<'CMAKE'
cmake_minimum_required(VERSION 3.16)
include("${SHIPYARD}/MavericksSparkle.cmake")
_mavericks_sparkle_comparison_key(MAVERICKS_XML_BUILD_VERSION "${VERSION}")
_mavericks_xml_text(MAVERICKS_XML_VERSION "${VERSION}")
configure_file("${SHIPYARD}/updater/Info.plist.in" "${OUTPUT}" @ONLY)
CMAKE
printf '# Release\n\n- Fixture.\n' > "$w/notes"
plist() {
 awk -v key="$1" '$0~("<key>" key "</key>") {getline;sub(/^.*<string>/,"");sub(/<\/string>.*$/,"");print}' "$w/Info.plist"
}
check() {
 v=$1;expected=$2
 cmake "-DSHIPYARD=$here" "-DVERSION=$v" "-DOUTPUT=$w/Info.plist" -P "$w/plist.cmake"
 [ "$(plist CFBundleVersion)" = "$expected" ] && [ "$(plist CFBundleShortVersionString)" = "$v" ] ||
  { echo "FAIL: updater identity for $v";exit 1; }
 sh "$here/scripts/gen_appcast.sh" Widget "$v" https://example.test/widget.pkg 10.9.5 \
  "$w/notes" 'sparkle:edSignature="fixture" length="1"' > "$w/feed"
 grep -qF "<sparkle:version>$expected</sparkle:version>" "$w/feed" &&
  grep -qF "<sparkle:shortVersionString>$v</sparkle:shortVersionString>" "$w/feed" ||
  { echo "FAIL: appcast identity for $v";exit 1; }
}
check 9.9p2-mavericks.4 9.9.2.4
git -C "$w" init -q
git -C "$w" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit --allow-empty -qm fixture
git -C "$w" tag 9.9p1-mavericks.99
git -C "$w" tag 9.9p2-mavericks.3
(cd "$w" && sh "$here/scripts/assert_appcast_upgradeable.sh" --appcast "$w/feed" --version 9.9p2-mavericks.4) > "$w/order" || exit 1
grep -q '> previous 9.9.2.3 (tag 9.9p2-mavericks.3)' "$w/order"
check 22.1.8-mavergreen.11 22.1.8.11
check 20261203 20261203
if cmake "-DSHIPYARD=$here" -DVERSION=1.2.3rc1 "-DOUTPUT=$w/invalid.plist" -P "$w/plist.cmake" > "$w/invalid.log" 2>&1;then
 echo 'FAIL: updater accepted a prerelease with no monotonic mapping'
 exit 1
fi
[ ! -e "$w/invalid.plist" ]
grep -q 'not purely dotted-numeric' "$w/invalid.log"
printf 'PASS: sparkle-comparison-key\n'
