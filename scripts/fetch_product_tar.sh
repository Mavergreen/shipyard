#!/bin/sh
# platform: host-agnostic
#   usage: fetch_product_tar.sh [--platform PLATFORM] [--thin ARCH | --clang22-siblings | --clang22-install PREFIX] SHORT VERSION DEST
#          The PLATFORM archive (default linux-x86_64, else another OS-ARCH host archive; macos-x86_64, macos-arm64 or macos-universal for a
#          standalone archive) of a pinned Mavergreen release, unpacked to DEST and verified against that
#          release's own SHA256SUMS, fetched afresh on every call; an archive SHA256SUMS does not list fails.
#          The release is the tag VERSION, or, only when that tag's SHA256SUMS cannot be fetched, VERSION with
#          one leading v added or removed (drydock's tags carry a v); the asset is always named for VERSION
#          without its v, and the stamp and every message name the tag used.
#          --thin ARCH (x86_64 or arm64) thins every Mach-O file in DEST that has more than one arch to ARCH,
#          failing on one without ARCH and leaving single-arch files alone. LIPO, else an installed clang22's
#          or clang22-cross's llvm-lipo (SHIPYARD_MG_PREFIX, default /usr/local/mavergreen), else the pinned
#          clang22's from fetch_clang22.sh, does the thinning.
#          A tree verified once carries a stamp of the pin's sha256, its tag, its --thin arch and the tree's identity (names, modes, sizes, mtimes); while all match, a call
#          trusts it without re-hashing the archive or the tree. DEST holds the product prefix's contents: a
#          linux archive's opt/mavergreen/SHORT/, a macOS standalone archive's top directory SHORT-VERSION/.
#          --clang22-install PREFIX is internal to install-products.sh. It checks Linux clang22
#          links against the installed siblings in PREFIX while the compiler is still staged.
# spec: README.md "Linux product archives" -- pinned user-owned toolchain caches
set -eu
usage='usage: fetch_product_tar.sh [--platform PLATFORM] [--thin ARCH | --clang22-siblings | --clang22-install PREFIX] SHORT VERSION DEST'
PLATFORM=linux-x86_64
THIN=
SPLIT=
INSTALL_PREFIX=
while :; do
  case "${1-}" in
    --clang22-siblings) SPLIT=--clang22-siblings; shift ;;
    --clang22-install)
      [ -n "${2:-}" ] || { echo "$usage" >&2; exit 2; }
      SPLIT=--clang22-install; INSTALL_PREFIX=$2; shift 2 ;;
    --platform) [ $# -ge 2 ] || { echo "$usage" >&2; exit 2; }; PLATFORM=$2; shift 2 ;;
    --thin) [ $# -ge 2 ] || { echo "$usage" >&2; exit 2; }; THIN=$2; shift 2
      case "$THIN" in x86_64|arm64) ;; *) echo "fetch_product_tar: --thin takes x86_64 or arm64, not '$THIN'" >&2; exit 2 ;; esac ;;
    *) break ;;
  esac
done
[ $# -eq 3 ] || { echo "$usage" >&2; exit 2; }
SELF="$(cd "$(dirname "$0")" && pwd)"
SHORT=$1; VERSION=$2; DEST=$3
case "$VERSION" in v*) BARE=${VERSION#v}; OTHER=$BARE ;; *) BARE=$VERSION; OTHER=v$VERSION ;; esac
for value in "$SHORT" "$VERSION" "$BARE"; do
  case "$value" in ''|.|..|*[!a-zA-Z0-9._-]*) echo "fetch_product_tar: invalid name/version '$value'" >&2; exit 2 ;; esac
done
while [ "${DEST%/}" != "$DEST" ]; do DEST=${DEST%/}; done
case "$DEST" in ''|.|..|/) echo 'fetch_product_tar: unsafe destination' >&2; exit 2 ;; esac
REPO="$(sh "$SELF/product-name.sh" repo "$SHORT")"
case "$PLATFORM" in
  macos-x86_64|macos-arm64|macos-universal) TOP="$SHORT-$BARE"; ASSET="$SHORT-$BARE-$PLATFORM.tar.gz" ;;
  *-*) TOP="opt/mavergreen/$SHORT"
    . "$SELF/lib/host-archive.sh"
    ASSET="$(shipyard_host_archive_name "$SHORT" "$BARE" "${PLATFORM%%-*}" "${PLATFORM#*-}" 2>/dev/null)" \
      || { echo "fetch_product_tar: unknown platform '$PLATFORM'" >&2; exit 2; } ;;
  *) echo "fetch_product_tar: unknown platform '$PLATFORM'" >&2; exit 2 ;;
esac
. "$SELF/mavericks_fetch.sh"
locked=
w="$(mktemp -d "${TMPDIR:-/tmp}/fetch_product_tar.XXXXXX")" || { echo 'fetch_product_tar: cannot make a temporary directory' >&2; exit 1; }
trap 'rm -rf "$w"; [ -z "$locked" ] || shipyard_lock_release "$DEST.lock"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
TAG=
for t in "$VERSION" "$OTHER"; do
  BASE="${MAVERGREEN_RELEASES:-https://github.com}/Mavergreen/$REPO/releases/download/$t"
  shipyard_curl_why=
  if shipyard_release_sha "$BASE" "$ASSET" > "$w/sha" 2> "$w/err"; then TAG=$t; break; fi
  [ -n "$shipyard_curl_why" ] || { cat "$w/err" >&2; echo "fetch_product_tar: no verified digest for $ASSET in $REPO's release $t" >&2; exit 1; }
  cat "$w/err" >> "$w/errs"
done
[ -n "$TAG" ] || { cat "$w/errs" >&2; echo "fetch_product_tar: $REPO has no release $VERSION or $OTHER: neither's SHA256SUMS could be fetched" >&2; exit 1; }
SHA="$(cat "$w/sha")"
CACHE="${MAVERGREEN_TAR_CACHE:-$HOME/.cache/mavergreen-tars}/$REPO/$TAG"
KEY="$SHA tag=$TAG${THIN:+ thin=$THIN}"
mkdir -p "$(dirname "$DEST")"
DEST="$(cd "$(dirname "$DEST")" && pwd -P)/$(basename "$DEST")"
case "$(basename "$DEST")" in .|..) echo 'fetch_product_tar: unsafe destination' >&2; exit 2 ;; esac
if [ -n "$SPLIT" ]; then
  [ "$SHORT:$PLATFORM:$THIN" = clang22:linux-x86_64: ] || { echo "$usage" >&2; exit 2; }
  KEY="$KEY split"
elif sh "$SELF/product-tar.sh" --trusted "$KEY" "$DEST"; then printf '%s\n' "$DEST"; exit 0; fi
if [ -n "$THIN" ] && [ -z "${LIPO:-}" ]; then
  for d in clang22 clang22-cross; do
    b="${SHIPYARD_MG_PREFIX:-/usr/local/mavergreen}/$d/bin/llvm-lipo"
    [ -n "${LIPO:-}" ] || [ ! -x "$b" ] || LIPO=$b
  done
  if [ -z "${LIPO:-}" ]; then
    cl="$(sh "$SELF/fetch_clang22.sh" "$SELF/../components/clang22")" \
      || { echo "fetch_product_tar: nothing to thin with: no LIPO, no installed clang22, and fetch_clang22.sh could not fetch the pinned one" >&2; exit 1; }
    LIPO="$cl/bin/llvm-lipo"
  fi
fi
[ -z "$THIN" ] || export LIPO
shipyard_fetch_verified "$BASE/$ASSET" "$SHA" "$CACHE" "$ASSET" || {
  echo "fetch_product_tar: could not fetch and verify $BASE/$ASSET${shipyard_fetch_why:+: $shipyard_fetch_why}" >&2; exit 1; }
shipyard_lock_take "$DEST.lock" "${SHIPYARD_LOCK_WAIT:-900}" || { echo "fetch_product_tar: lock timeout: $DEST.lock" >&2; exit 1; }
locked=1
sh "$SELF/product-tar.sh" --top "$TOP" $SPLIT ${INSTALL_PREFIX:+"$INSTALL_PREFIX"} ${THIN:+--thin "$THIN"} "$CACHE/$ASSET" "$KEY" "$DEST"
printf '%s\n' "$DEST"
