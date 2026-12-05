#!/bin/sh
# platform: macOS-only -- uses the host's system installer certificate trust.
# spec: tests/policy-installer-signer-test.sh -- report the SHA-256 of the exact bytes verified by pkgutil.
#   usage: installer-signer.sh PKG 'Developer ID Installer: Name (TEAMID)'
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
if [ "$#" -ne 2 ] || [ ! -r "$1" ] || [ ! -f "$1" ] || [ -L "$1" ];then
 echo 'installer-signer: supply a regular package and the pinned Developer ID Installer identity' >&2
 exit 2
fi
case "$2" in 'Developer ID Installer: '?*) ;; *) echo 'installer-signer: invalid pinned identity' >&2; exit 2;;esac
if [ ! -x /usr/sbin/pkgutil ];then
 echo 'installer-signer: system pkgutil is unavailable' >&2
 exit 2
fi
pkg=$1
case "$pkg" in /*);;*)pkg=$PWD/$pkg;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/installer-signer.XXXXXX");trap 'rm -rf "$w"' EXIT
cp "$pkg" "$w/input.pkg" || exit 2
if ! /usr/sbin/pkgutil --check-signature "$w/input.pkg" > "$w/report" 2> "$w/error";then
 echo 'installer-signer: the package signature did not validate' >&2
 exit 1
fi
status=0
SHIPYARD_EXPECTED_INSTALLER_SIGNER="$2" awk -f "$SELF/installer-signer.awk" "$w/report" || status=$?
case "$status" in
 0) ;;
 1)echo 'installer-signer: the package does not have the trusted pinned signer' >&2;exit 1;;
 *)echo 'installer-signer: the installer signature report is incomplete or ambiguous' >&2;exit 2;;
esac
shasum -a 256 < "$w/input.pkg" > "$w/hash" || exit 2
read -r digest remainder < "$w/hash"
printf '%s\n' "$digest"
