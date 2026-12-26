#!/bin/sh
# platform: host-agnostic
#   usage: fetch_cctools.sh PIN_DIR DEST
#          Makes DEST the cctools release PIN_DIR/version names, a prefix holding bin/ld and bin/nmedit, and prints
#          it. PIN_DIR is a product's components/cctools. cctools' ld64 is the family's one linker that writes the
#          MH_KEXT_BUNDLE 10.9's kernel loads, on any host (build-kext.sh). On Linux it is the release's
#          linux-x86_64 archive, verified against the release's SHA256SUMS and unpacked by product-tar.sh; its root is
#          cctools/, not the opt/mavergreen/cctools/ fetch_product_tar.sh requires, so it is fetched here. Retire that
#          for fetch_product_tar.sh once cctools' archive takes that layout. On a Mac, 10.9 included, it is the
#          release's pkg, through fetch_product_pkg.sh. A finished DEST records its release and host in
#          DEST/.version; a call that finds those, and both tools, fetches nothing, so a suite can ask in every test
#          and a guest can be handed the tree. Any other DEST is REPLACED whole, once the new tree is verified. Calls
#          for one DEST take turns through DEST.fetch.lock, so only the first fetches. CCTOOLS_HOST (linux or mac)
#          replaces the host's own answer. Exit 1 on a failed fetch, an archive SHA256SUMS does not list or a release
#          without those tools, 2 on a usage error or a malformed pin.
# spec: tests/fetch-cctools-test.sh
set -eu
S="$(cd "$(dirname "$0")" && pwd)"
die() { echo "fetch_cctools: $*" >&2; exit 1; }
[ $# -eq 2 ] && [ -d "$1" ] && [ -n "$2" ] || { echo "usage: fetch_cctools.sh PIN_DIR DEST (PIN_DIR is a components/cctools directory)" >&2; exit 2; }
case "$2" in .|..|*/|*/.|*/..) echo "fetch_cctools: refusing DEST '$2'" >&2; exit 2 ;; esac
[ -f "$1/version" ] || { echo "fetch_cctools: $1 has no version file" >&2; exit 2; }
V="$(tr -d ' \t\n' < "$1/version")"
case "$V" in ''|.|..|*[!a-zA-Z0-9._-]*) echo "fetch_cctools: $1/version holds '$V', not a release tag" >&2; exit 2 ;; esac
host="${CCTOOLS_HOST:-}"
if [ -z "$host" ]; then
  case "$(uname -s)" in
    Linux)
      [ "$(uname -m)" = x86_64 ] || die "cctools publishes a Linux archive for x86_64 hosts only, not $(uname -m)"
      host=linux ;;
    Darwin) host=mac ;;
    *) die "cctools runs on Linux and on a Mac, not on $(uname -s)" ;;
  esac
fi
case "$host" in linux|mac) ;; *) echo "fetch_cctools: CCTOOLS_HOST is '$host', not linux or mac" >&2; exit 2 ;; esac
mkdir -p "$(dirname "$2")"
D="$(cd "$(dirname "$2")" && pwd -P)/$(basename "$2")"
ready() { [ "$(cat "$D/.version" 2>/dev/null || :)" = "$V $host" ] && [ -x "$D/bin/ld" ] && [ -x "$D/bin/nmedit" ]; }
if ready; then printf '%s\n' "$D"; exit 0; fi
. "$S/mavericks_fetch.sh"
shipyard_lock_take "$D.fetch.lock" "${SHIPYARD_LOCK_WAIT:-900}" \
  || die "$D.fetch.lock is still held after ${shipyard_lock_waited}s; remove it if no fetch of $D is running"
trap 'shipyard_lock_release "$D.fetch.lock"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
if ready; then printf '%s\n' "$D"; exit 0; fi
# platform: a stamp vouches for the tree as unpacked, and this one has lost something or is another host's: without
#           it, product-tar.sh and fetch_product_pkg.sh replace DEST rather than refuse or keep it
rm -f "$D/.mavergreen-archive-sha256" "$D.stamp"
case "$host" in
  linux)
    asset="cctools-$V-linux-x86_64.tar.gz"
    BASE="${MAVERGREEN_RELEASES:-https://github.com}/Mavergreen/cctools/releases/download/$V"
    cache="${MAVERGREEN_TAR_CACHE:-$HOME/.cache/mavergreen-tars}/cctools/$V"
    sha="$(shipyard_release_sha "$BASE" "$asset")" || die "no verified digest for $asset"
    shipyard_fetch_verified "$BASE/$asset" "$sha" "$cache" "$asset" >&2 \
      || die "could not fetch and verify $BASE/$asset${shipyard_fetch_why:+: $shipyard_fetch_why}"
    sh "$S/product-tar.sh" --top cctools "$cache/$asset" "$sha" "$D" >&2 || die "could not unpack $asset to $D" ;;
  mac) sh "$S/fetch_product_pkg.sh" cctools "$V" "$D" >/dev/null || die "could not fetch and verify cctools $V's pkg" ;;
esac
for t in ld nmedit; do [ -x "$D/bin/$t" ] || die "cctools $V ($host) has no bin/$t"; done
printf '%s %s\n' "$V" "$host" > "$D/.version"
printf '%s\n' "$D"
