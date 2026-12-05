#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-display-register-test.sh -- verify the staged product title and registered updater bundle labels.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/lib/standalone-tree.sh"
[ "$#" = 3 ] && [ -n "$2" ] && [ -f "$3" ] && [ ! -L "$3" ] || {
 printf '%s\n' 'usage: display-register.sh PRODUCT DISPLAY_NOUN PKG' >&2;exit 2;
}
product=$1;noun=$2;package=$3
case "$package" in /*);;*)package=$PWD/$package;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/display-register.XXXXXX")
trap 'rm -rf "$w"' EXIT
blocked() { printf 'display-register: %s\n' "$1" >&2;exit 2; }
fail() { printf 'display-register: %s\n' "$1" >&2;exit 1; }
identifier=$(sh "$SELF/product-name.sh" identifier "$product") || blocked 'cannot resolve the registered product'
updater=$(sh "$SELF/product-name.sh" updater-app "$product") || blocked 'cannot resolve the registered updater path'
reader=$(sh "$SELF/fetch_stevedore.sh") || blocked 'the pinned plist reader is unavailable'
cp "$package" "$w/input.pkg" || blocked 'cannot capture the selected package'
shasum -a 256 < "$w/input.pkg" > "$w/hash" && read -r digest rest < "$w/hash" || blocked 'cannot identify the package bytes'
tree=$w/tree
sh "$SELF/pkg_read.sh" expand "$w/input.pkg" "$w/expanded" &&
 sh "$SELF/pkg_read.sh" volume "$w/expanded" "$tree" || blocked 'cannot read the installed package payload'
title=$(sh "$SELF/pkg_read.sh" title "$w/expanded") || blocked 'cannot read the package title'
regular() {
 shipyard_standalone_real_parents "$tree" "$1" && [ -f "$tree/$1" ] && [ ! -L "$tree/$1" ]
}
field() {
 "$reader" plist get "$tree/$1" "$2" 2>/dev/null
}
manifest=usr/local/mavergreen/$product/mavergreen.plist
regular "$manifest" || blocked 'the registered product manifest is missing'
actual_id=$(field "$manifest" identifier) && actual_product=$(field "$manifest" product) ||
 blocked 'cannot read product identity'
[ "$actual_id:$actual_product" = "$identifier:$product" ] || fail 'the package identity differs from the requested product'
version=$(field "$manifest" version) && feed=$(field "$manifest" appcast) || blocked 'cannot read product version and appcast fields'
case "$title" in "$noun for Mavericks"|"$noun for Mavericks $version");;
 *)fail "package title must use '$noun for Mavericks'";;
esac
info=$updater/Contents/Info.plist
if [ -n "$feed" ] || [ -e "$tree/$info" ] || [ -L "$tree/$info" ];then
 regular "$info" || blocked 'the registered updater bundle Info.plist is missing'
 name=$(field "$info" CFBundleName) || blocked 'cannot read updater CFBundleName'
 [ "$name" = "Mavericks $noun" ] || fail "updater CFBundleName must be 'Mavericks $noun'"
 if "$reader" plist has "$tree/$info" CFBundleDisplayName > /dev/null 2>&1;then
  name=$(field "$info" CFBundleDisplayName) || blocked 'cannot read updater CFBundleDisplayName'
  [ "$name" = "Mavericks $noun" ] || fail "updater CFBundleDisplayName must be 'Mavericks $noun'"
 fi
fi
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tpackaged-display-metadata\nidentity\texecution-authority\tnone\n'
 printf 'identity\tpackage-sha256\t%s\n' "$digest"
 printf 'result\tdisplay-register\tpass\t%s\tpackaged product title and observed updater labels use their display registers\t-\nend\t4\n' "$product"
} > "$w/report"
sh "$SELF/policy/format.sh" validate "$w/report" || exit 2
cat "$w/report"
