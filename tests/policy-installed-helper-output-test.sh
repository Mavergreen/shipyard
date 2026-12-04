#!/bin/sh
# platform: host-agnostic
# spec: scripts/mavergreen.sh -- read the stamped installed version and complete inventory rows from the selected target volume.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/installed-helper-output.XXXXXX")
trap 'rm -rf "$w"' EXIT
sd=$(sh "$scripts/fetch_stevedore.sh")
base_version=4.12.3
volume=$w/volume
SOURCE_DATE_EPOCH=1700000000 sh "$scripts/build-base-component.sh" --version "$base_version" --out "$w/base.pkg" > "$w/build-log" 2>&1 ||
 { cat "$w/build-log";exit 1; }
sh "$scripts/pkg_read.sh" expand "$w/base.pkg" "$w/expanded"
sh "$scripts/pkg_read.sh" volume "$w/base.pkg" "$volume"
sh "$w/expanded/Scripts/postinstall" "$w/base.pkg" "$volume/" "$volume/"
helper=$volume/usr/local/bin/mavergreen
[ -x "$helper" ]
mg() { STEVEDORE="$sd" MAVERGREEN_PLISTBUDDY="$w/no-plistbuddy" sh "$helper" --root "$volume" "$@"; }
observe() {
 STEVEDORE="$sd" MAVERGREEN_PLISTBUDDY="$w/no-plistbuddy" sh "$scripts/policy/rules/installed-helper.sh" "mavergreen-$1" --root "$volume"
}
[ "$(observe version)" = "$base_version" ] || { echo 'FAIL: installed helper did not report its package stamp';exit 1; }
[ "$(observe list)" = '' ] || { echo 'FAIL: the base helper produced a product inventory row';exit 1; }
product() {
 short=$1;group=$2;line=$3;version=$4
 mkdir -p "$volume/usr/local/mavergreen/$short/share"
 printf 'fixture data\n' > "$volume/usr/local/mavergreen/$short/share/readme"
 sh "$scripts/render-manifest.sh" --stage "$volume" --product "$short" --name Fixture --version "$version" --group "$group" --line "$line"
}
product go126 go 126 1.26.8-mavericks.2
product go127 go 127 1.27.1-mavericks.1
product openssh openssh '' 9.9p2-mavericks.4
mg select go go126
printf '%s\n' 'go126 go 126 1.26.8-mavericks.2 selected' 'go127 go 127 1.27.1-mavericks.1' 'openssh openssh - 9.9p2-mavericks.4' > "$w/expected"
observe list > "$w/list"
cmp -s "$w/expected" "$w/list" || { echo 'FAIL: installed helper changed the ordered list fields';cat "$w/list";exit 1; }
if [ -x /usr/libexec/PlistBuddy ];then
 MAVERGREEN_PLISTBUDDY=/usr/libexec/PlistBuddy sh "$helper" --root "$volume" list > "$w/native-list"
 cmp -s "$w/expected" "$w/native-list"
fi
mf=$volume/usr/local/mavergreen/openssh/mavergreen.plist
sed '/<key>version<\/key>/{N;d;}' "$mf" > "$w/no-version"
cp "$w/no-version" "$mf"
if observe list > "$w/partial" 2> "$w/failure";then
 echo 'FAIL: list accepted an installed manifest without its version'
 exit 1
fi
[ ! -s "$w/partial" ] || { echo 'FAIL: list printed incomplete inventory rows';cat "$w/partial";exit 1; }
grep -q 'openssh.*version' "$w/failure"
printf 'PASS: policy-installed-helper-output\n'
