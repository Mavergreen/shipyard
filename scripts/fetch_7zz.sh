#!/bin/sh
# platform: host-agnostic
#   usage: fetch_7zz.sh
#          Prints the absolute path of official ip7z/7zip's pinned Linux x86_64 7zz (scripts/7zz.pin).
#          Other hosts fail. The release tar.xz is SHA256-verified on every call, then only 7zz is
#          unpacked and its version checked before publishing. Cached executables are never trusted.
#          SEVENZIP_CACHE replaces ${XDG_CACHE_HOME:-$HOME/.cache}/mavergreen-pkgs/7zip; root uses
#          root's passwd home/.cache regardless of HOME/XDG_CACHE_HOME (SEVENZIP_EUID/SEVENZIP_ROOT_HOME
#          are test-only overrides). The cache contains VERSION/{7zz,7zVERSION-linux-x64.tar.xz}.
#          SEVENZIP_RELEASES replaces https://github.com/ip7z/7zip/releases/download (tests use file://).
#          Needs curl, tar with XZ support and sha256sum or shasum. Exit 1 on verification/host/fetch
#          failure, 2 on usage error. Nothing from a disk image is involved in fetching this host tool.
set -eu
[ $# -eq 0 ] || { echo 'usage: fetch_7zz.sh' >&2; exit 2; }
SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
die() { echo "fetch_7zz: $*" >&2; exit 1; }
[ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ] || die 'only Linux x86_64 is supported'
V=$(sed -n 's/^SEVENZIP_VERSION=//p' "$SELF/7zz.pin")
SHA=$(sed -n 's/^SEVENZIP_SHA256=//p' "$SELF/7zz.pin")
printf '%s\n' "$V" | LC_ALL=C grep -Eq '^[0-9]{2}\.[0-9]{2}$' || die 'invalid SEVENZIP_VERSION in 7zz.pin'
printf '%s\n' "$SHA" | LC_ALL=C grep -Eq '^[0-9a-f]{64}$' || die 'invalid SEVENZIP_SHA256 in 7zz.pin'
if [ "${SEVENZIP_EUID:-$(id -u)}" = 0 ]; then
  base="${SEVENZIP_ROOT_HOME:-$(eval "printf %s ~root")}/.cache"
else
  base="${XDG_CACHE_HOME:-$HOME/.cache}"
fi
CACHE="${SEVENZIP_CACHE:-$base/mavergreen-pkgs/7zip}/$V"
mkdir -p "$CACHE"
CACHE=$(CDPATH= cd -- "$CACHE" && pwd -P)
asset="7z$(printf '%s' "$V" | tr -d .)-linux-x64.tar.xz"
. "$SELF/mavericks_fetch.sh"
shipyard_fetch_verified "${SEVENZIP_RELEASES:-https://github.com/ip7z/7zip/releases/download}/$V/$asset" "$SHA" "$CACHE" "$asset" >&2 || die "cannot fetch and verify $asset"
tmp=$(mktemp -d "$CACHE/.unpack.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
tar -xJf "$CACHE/$asset" -C "$tmp" 7zz || die "cannot unpack 7zz from $asset"
[ -f "$tmp/7zz" ] && [ ! -L "$tmp/7zz" ] || die "$asset holds no regular 7zz"
chmod +x "$tmp/7zz"
"$tmp/7zz" i > "$tmp/version" || die '7zz cannot run'
awk -v v="$V" '$1 == "7-Zip" && $2 == "(z)" && $3 == v { ok = 1 } END { exit !ok }' "$tmp/version" || die "7zz does not report version $V"
[ ! -L "$CACHE/7zz" ] && { [ ! -e "$CACHE/7zz" ] || [ -f "$CACHE/7zz" ]; } || die "cached executable is not a regular file: $CACHE/7zz"
mv -f "$tmp/7zz" "$CACHE/7zz"
printf '%s\n' "$CACHE/7zz"
