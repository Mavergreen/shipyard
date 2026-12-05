#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-target-installed-version-test.sh -- check the version in package and target volume manifests without running an installer.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
if [ "$#" != 3 ] || [ ! -f "$1" ] || [ -L "$1" ] || [ ! -d "$2" ];then
 printf '%s\n' 'usage: target-installed-version.sh PKG TARGET_ROOT EXPECTED_VERSION' >&2;exit 2
fi
case "$3" in ''|*[!A-Za-z0-9_.+-]*)exit 2;;esac
package=$1;expected=$3
root=$(CDPATH='' cd "$2" && pwd -P) || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/target-installed-version.XXXXXX")
trap 'rm -rf "$w"' EXIT
blocked() { printf 'target-installed-version: %s\n' "$1" >&2;exit 2; }
fail() { printf 'target-installed-version: %s\n' "$1" >&2;exit 1; }
hash() { shasum -a 256 < "$1" > "$w/hash" && read -r sha rest < "$w/hash" && printf '%s\n' "$sha"; }
case "$package" in /*);;*)package=$PWD/$package;;esac
cp "$package" "$w/package.pkg" || blocked 'cannot capture the selected package'
original=$(hash "$w/package.pkg") || blocked 'cannot identify the captured package bytes'
sh "$SELF/pkg_read.sh" manifest "$w/package.pkg" "$w/package.plist" || blocked 'cannot read a unique package manifest'
reader=$(sh "$SELF/fetch_stevedore.sh") || blocked 'cannot find the pinned plist reader'
field() {
 "$reader" plist get "$1" "$2" 2>/dev/null
}
packaged_version=$(field "$w/package.plist" version) || blocked 'the selected package has no readable version'
[ "$packaged_version" = "$expected" ] || fail "selected package version is $packaged_version, expected $expected"
product=$(field "$w/package.plist" product) || blocked 'the selected package has no readable product'
registered=$(sh "$SELF/product-name.sh" identifier "$product") || blocked 'the selected package product is unregistered'
identifier=$(field "$w/package.plist" identifier) || blocked 'the selected package has no readable identifier'
[ "$identifier" = "$registered" ] || fail 'the package manifest identity differs from its registered product'
directory=${root%/}/usr/local/mavergreen/$product
manifest=$directory/mavergreen.plist
[ ! -L "$manifest" ] || blocked 'the target manifest is a symlink'
[ -f "$manifest" ] || fail "installed manifest is missing for $product"
physical=$(CDPATH='' cd "$directory" && pwd -P) || blocked 'cannot resolve the product install directory'
[ "$physical" = "$directory" ] || blocked 'the product install directory traverses a symlink'
cp "$manifest" "$w/installed.plist" && cmp -s "$manifest" "$w/installed.plist" ||
 blocked 'cannot capture an unchanged installed manifest'
installed_product=$(field "$w/installed.plist" product) || blocked 'cannot read the installed product'
installed_id=$(field "$w/installed.plist" identifier) || blocked 'cannot read the installed identifier'
[ "$installed_product:$installed_id" = "$product:$identifier" ] || fail 'the installed product identity differs from the package'
installed=$(field "$w/installed.plist" version) || blocked 'cannot read the installed version'
[ "$installed" = "$expected" ] || fail "installed version is $installed, expected $expected"
manifest_sha=$(hash "$w/installed.plist") || blocked 'cannot identify the installed manifest bytes'
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\ttarget-volume-manifest\nidentity\texecution-authority\tnone\n'
 printf 'identity\tpackage-sha256\t%s\nidentity\tinstalled-manifest-sha256\t%s\n' "$original" "$manifest_sha"
 printf 'identity\tproduct\t%s\nidentity\tversion\t%s\n' "$product" "$expected"
 printf 'result\ttarget-version\tpass\t%s\tselected package and installed manifest carry the same expected identity and version\t-\nend\t7\n' "$product"
} > "$w/report"
sh "$SELF/policy/format.sh" validate "$w/report" || exit 2
cat "$w/report"
