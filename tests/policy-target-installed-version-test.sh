#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/target-installed-version.sh -- bind a measured target manifest to the expected version and the actual package.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/target-installed-version-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
check=$here/scripts/policy/target-installed-version.sh
relative=usr/local/mavergreen/openssh/mavergreen.plist
mkdir -p "$w/stage/${relative%/*}" "$w/guest/${relative%/*}"
cat > "$w/stage/$relative" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>product</key><string>openssh</string>
<key>identifier</key><string>dev.mavergreen.openssh</string>
<key>version</key><string>10.6p2-mavericks.16</string>
</dict></plist>
PLIST
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/stage" \
 --identifier dev.mavergreen.openssh --version 10.6p2-mavericks.16 --install-location / --out "$w/openssh.pkg" > "$w/build"
run() {
 want=$1;shift
 rc=0
 sh "$check" "$w/openssh.pkg" "$w/guest" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/error";printf 'FAIL: got exit %s, expected %s\n' "$rc" "$want";exit 1; }
 [ "$want" = 0 ] || [ ! -s "$w/out" ]
}
cp "$w/stage/$relative" "$w/guest/$relative"
run 0 10.6p2-mavericks.16
sh "$here/scripts/policy/format.sh" validate "$w/out"
digest=$(shasum -a 256 "$w/openssh.pkg" | cut -d ' ' -f 1)
grep -Fq "$(printf 'identity\tpackage-sha256\t%s' "$digest")" "$w/out"
run 1 10.6p2-mavericks.17
grep -Fq 'selected package' "$w/error"
sed 's/mavericks.16/mavericks.14/' "$w/stage/$relative" > "$w/guest/$relative"
run 1 10.6p2-mavericks.16
grep -Fq 'installed version is' "$w/error"
sed 's/dev.mavergreen.openssh/dev.mavergreen.other/' "$w/stage/$relative" > "$w/guest/$relative"
run 1 10.6p2-mavericks.16
grep -Fq 'installed product identity' "$w/error"
rm "$w/guest/$relative"
run 1 10.6p2-mavericks.16
ln -s "$w/stage/$relative" "$w/guest/$relative"
run 2 10.6p2-mavericks.16
printf 'PASS: policy-target-installed-version\n'
