#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/installer-signer.sh -- native signature must be trusted and from the exact pinned leaf.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-installer-signer.XXXXXX");trap 'rm -rf "$w"' EXIT
signer='Developer ID Installer: Fixture Upstream (RULE123456)'
check() {
 want=$1
 shift
 printf '%s\n' "$@" > "$w/report"
 rc=0
 SHIPYARD_EXPECTED_INSTALLER_SIGNER="$signer" LC_ALL=C awk -f "$here/scripts/policy/installer-signer.awk" "$w/report" || rc=$?
 [ "$rc" = "$want" ]
}
modern='Status: signed by a developer certificate issued by Apple for distribution'
legacy='Status: signed by a certificate trusted by Mac OS X'
check 0 "$modern" 'Certificate Chain:' "  1. $signer" '  2. Apple Root CA'
check 0 "$legacy" 'Certificate Chain:' "  1. $signer"
check 1 "$modern" 'Certificate Chain:' '  1. Developer ID Installer: Different Vendor (RULE567890)' "  2. $signer"
check 1 "$modern" 'Certificate Chain:' "  1. $signer impostor"
check 1 'Status: signed by an untrusted certificate' 'Certificate Chain:' "  1. $signer"
check 2 "$modern" "1. $signer"
check 2 "$modern" 'Certificate Chain:' "  1. $signer" "  1. $signer"
printf 'not a package\n' > "$w/unsigned.pkg"
want=2
[ ! -x /usr/sbin/pkgutil ] || want=1
rc=0
sh "$here/scripts/policy/installer-signer.sh" "$w/unsigned.pkg" "$signer" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = "$want" ] && [ ! -s "$w/out" ]
printf 'PASS: policy-installer-signer\n'
