#!/bin/sh
# usage: swap-base.sh IN.pkg TEMPLATE OUT.pkg -- replace only the base component's postinstall
set -eu
w="$(mktemp -d /tmp/swap.XXXXXX)"
pkgutil --expand "$1" "$w/x"
v="$(sed -n 's/.*identifier="dev.mavergreen.base".* version="\([0-9.]*\)" format.*/\1/p' "$w/x/mavergreen-base.pkg/PackageInfo")"
[ -n "$v" ] || { echo "no base version" >&2; exit 1; }
sed "s/@MAVERGREEN_VERSION@/$v/" "$2" > "$w/x/mavergreen-base.pkg/Scripts/postinstall"
chmod 755 "$w/x/mavergreen-base.pkg/Scripts/postinstall"
pkgutil --flatten "$w/x" "$3"
echo "swapped base $v into $3"
