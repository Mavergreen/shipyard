#!/bin/sh
# platform: host-agnostic
#   usage: fetch_product_tar.sh [--platform PLATFORM] SHORT VERSION DEST
#          The PLATFORM archive (default linux-x86_64; macos-x86_64, macos-arm64 or macos-universal for a
#          standalone archive) of a pinned Mavergreen release, unpacked to DEST and verified against that
#          release's own SHA256SUMS, fetched afresh on every call; an archive SHA256SUMS does not list fails.
#          A tree verified once carries a stamp of the pin's sha256 and the tree's identity (names, modes, sizes, mtimes); while both match, a call
#          trusts it without re-hashing the archive or the tree. DEST holds the product prefix's contents: a
#          linux archive's opt/mavergreen/SHORT/, a macOS standalone archive's top directory SHORT-VERSION/.
# spec: README.md "Linux product archives" -- pinned user-owned toolchain caches
set -eu
usage='usage: fetch_product_tar.sh [--platform PLATFORM] SHORT VERSION DEST'
PLATFORM=linux-x86_64
if [ "${1-}" = --platform ]; then [ $# -ge 2 ] || { echo "$usage" >&2; exit 2; }; PLATFORM=$2; shift 2; fi
[ $# -eq 3 ] || { echo "$usage" >&2; exit 2; }
SELF="$(cd "$(dirname "$0")" && pwd)"
SHORT=$1; VERSION=$2; DEST=$3
for value in "$SHORT" "$VERSION"; do
  case "$value" in ''|.|..|*[!a-zA-Z0-9._-]*) echo "fetch_product_tar: invalid name/version '$value'" >&2; exit 2 ;; esac
done
while [ "${DEST%/}" != "$DEST" ]; do DEST=${DEST%/}; done
case "$DEST" in ''|.|..|/) echo 'fetch_product_tar: unsafe destination' >&2; exit 2 ;; esac
REPO="$(sh "$SELF/product-name.sh" repo "$SHORT")"
CACHE="${MAVERGREEN_TAR_CACHE:-$HOME/.cache/mavergreen-tars}/$REPO/$VERSION"
case "$PLATFORM" in
  linux-x86_64) TOP="opt/mavergreen/$SHORT" ;;
  macos-x86_64|macos-arm64|macos-universal) TOP="$SHORT-$VERSION" ;;
  *) echo "fetch_product_tar: unknown platform '$PLATFORM'" >&2; exit 2 ;;
esac
ASSET="$SHORT-$VERSION-$PLATFORM.tar.gz"
BASE="${MAVERGREEN_RELEASES:-https://github.com}/Mavergreen/$REPO/releases/download/$VERSION"
. "$SELF/mavericks_fetch.sh"
SHA="$(shipyard_release_sha "$BASE" "$ASSET")" || { echo "fetch_product_tar: no verified digest for $ASSET" >&2; exit 1; }
mkdir -p "$(dirname "$DEST")"
DEST="$(cd "$(dirname "$DEST")" && pwd -P)/$(basename "$DEST")"
case "$(basename "$DEST")" in .|..) echo 'fetch_product_tar: unsafe destination' >&2; exit 2 ;; esac
if python3 "$SELF/product-tar.py" --trusted "$SHA" "$DEST"; then printf '%s\n' "$DEST"; exit 0; fi
shipyard_fetch_verified "$BASE/$ASSET" "$SHA" "$CACHE" "$ASSET" || {
  echo "fetch_product_tar: could not fetch and verify $BASE/$ASSET${shipyard_fetch_why:+: $shipyard_fetch_why}" >&2; exit 1; }
shipyard_lock_take "$DEST.lock" "${SHIPYARD_LOCK_WAIT:-900}" || { echo "fetch_product_tar: lock timeout: $DEST.lock" >&2; exit 1; }
trap 'shipyard_lock_release "$DEST.lock"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
python3 "$SELF/product-tar.py" --top "$TOP" "$CACHE/$ASSET" "$SHA" "$DEST"
printf '%s\n' "$DEST"
