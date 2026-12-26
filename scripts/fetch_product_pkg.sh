#!/bin/sh
# platform: host-agnostic
#   usage: fetch_product_pkg.sh [--with-deps] [--asset NAME] SHORT VERSION DEST
#          One component of a pinned Mavergreen release's .pkg, for a build that consumes another family
#          product (librecaulk.a out of Recaulk's pkg, say). SHORT is a short name in the registry
#          (scripts/product-names, or $MAVERGREEN_PRODUCT_NAMES), which supplies the repo and the
#          component's pkg identifier, so a caller cannot disagree with the registry. VERSION is the
#          release tag. NAME is the release asset, default SHORT-VERSION.pkg; pass it where a product's
#          pkg is named otherwise. The pkg is fetched once into
#          ${MAVERGREEN_PKG_CACHE:-$HOME/Library/Caches/mavergreen-pkgs}/REPO/VERSION (stamped, locked while
#          fetched, and REPO's versions unused for 3 days evicted but the newest 2: cache-versions.sh) and verified by
#          mavericks_fetch.sh's shipyard_fetch_verified against the release's SHA256SUMS, which is fetched
#          afresh on every call; an asset SHA256SUMS does not list fails. The component is picked by its
#          PackageInfo identifier, never by position (a product archive lists dev.mavergreen.base first).
#          DEST is REPLACED by its usr/local/mavergreen/SHORT tree, extracted beside DEST and swapped in,
#          unless DEST.stamp says DEST already holds this very pkg's tree: then DEST is kept, since a
#          parallel build may be running a compiler out of it. Calls for one DEST take turns through the
#          lock file DEST.lock, waiting up to SHIPYARD_LOCK_WAIT seconds (default 900) for it.
#          It needs cpio and gzip to unpack the Payload, which a bare Linux image may lack: without either
#          it exits 2 before fetching, naming the package to install.
#          A Payload holding an AppleDouble member (._*) is refused, naming the first. pkg_read.sh reads the pkg.
#          Prints DEST on stdout; progress goes to stderr. Exit 1 on a failed fetch, checksum or
#          extraction, or an AppleDouble member; 2 on a usage error, a missing cpio or gzip, or a
#          registry that cannot answer.
#          --with-deps also makes the tree's links to other products work. A pkg's programs may load a
#          require's libraries through a link, deps/NAME -> ../../NAME, which resolves only where NAME's
#          pkg is installed too; for each such link NAME's tree is put beside DEST, its own links followed
#          likewise. (A deps/NAME of any other form is left alone.) NAME must be among the `requires` of
#          DEST's mavergreen.plist. The release is install-products.sh --resolve's answer: NAME's latest,
#          which must meet the floor that entry declares, if any. A NAME already beside DEST that meets the
#          floor is kept, so a running build's libraries are not swapped. One below it is replaced if this
#          script put it there (NAME.stamp), else refused. Without the flag DEST's links are left dangling.
#          MAVERGREEN_RELEASES replaces https://github.com (the tests serve a file:// tree).
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
usage() { echo "usage: fetch_product_pkg.sh [--with-deps] [--asset NAME] SHORT VERSION DEST" >&2; exit 2; }
ASSET=""; DEPS=""
while :; do
  case "${1:-}" in
    --asset) [ $# -ge 2 ] || usage; ASSET=$2; shift 2 ;;
    --with-deps) DEPS=1; shift ;;
    *) break ;;
  esac
done
[ $# -eq 3 ] || usage
SHORT=$1; VERSION=$2; DEST=$3
while [ "${DEST%/}" != "$DEST" ]; do DEST="${DEST%/}"; done
case "$DEST" in ''|.|..) echo "fetch_product_pkg: refusing DEST '$DEST'" >&2; exit 2 ;; esac
case "$VERSION" in ''|*/*|.|..) echo "fetch_product_pkg: '$VERSION' is not a release tag" >&2; exit 2 ;; esac
for tool in cpio gzip; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "fetch_product_pkg: needs $tool to unpack the pkg's Payload; install the $tool package" >&2; exit 2; }
done
lookup() {
  _v="$(sh "$SELF/product-name.sh" "$1" "$SHORT")" && return 0
  _rc=$?
  echo "fetch_product_pkg: the registry has no $1 for '$SHORT'" >&2; exit "$_rc"
}
lookup repo; REPO=$_v
lookup identifier; ID=$_v
[ -n "$ASSET" ] || ASSET="$SHORT-$VERSION.pkg"
BASE="${MAVERGREEN_RELEASES:-https://github.com}/Mavergreen/$REPO/releases/download/$VERSION"
CACHE="${MAVERGREEN_PKG_CACHE:-$HOME/Library/Caches/mavergreen-pkgs}/$REPO/$VERSION"
. "$SELF/mavericks_fetch.sh"
. "$SELF/cache-versions.sh"
. "$SELF/lib/vercmp.sh"
. "$SELF/lib/requires.sh"

# spec: tests/fetch_product_pkg.bats "deps" -- every tree is whole and stamped before its links are followed,
#       and a kept tree's links are followed too, so whatever a failed call left out, the next one adds.
deps_die() { echo "fetch_product_pkg: $ID $VERSION: $*" >&2; exit 1; }
follow() {  # $1 = tree: put each product its links name beside DEST, or keep the one there; queue theirs
  : > "$tmp/links"
  for l in "$1/deps"/*; do
    [ -L "$l" ] || continue
    n="${l##*/}"
    [ "$(readlink "$l")" != "../../$n" ] || printf '%s\n' "$n" >> "$tmp/links"
  done
  [ -s "$tmp/links" ] || return 0
  if [ -z "$sd" ]; then sd="$(sh "$SELF/fetch_stevedore.sh")" || deps_die "no stevedore to read requires with"; fi
  STEVEDORE=$sd; export STEVEDORE
  mavergreen_requires "$sd" "$1/mavergreen.plist" "$tmp/err" all > "$tmp/requires" || deps_die "$1$(cat "$tmp/err")"
  set -- "$1"
  while IFS= read -r n; do
    spec=""
    while IFS= read -r r; do [ "${r%%>=*}" != "$n" ] || { spec=$r; break; }; done < "$tmp/requires"
    [ -n "$spec" ] || deps_die "$1/deps/$n links to $n, which its mavergreen.plist does not require"
    d="${DEST%/*}/$n"
    if [ -e "$d" ] || [ -L "$d" ]; then
      have="$("$sd" plist get "$d/mavergreen.plist" version 2>/dev/null)" || have=""
      met=""
      if [ -n "$have" ]; then
        case "$spec" in
          *'>='*) c="$(mavergreen_vercmp "$have" "${spec#*>=}")" || deps_die "cannot order $n $have against $spec"
            [ "$c" -lt 0 ] || met=1 ;;
          *) met=1 ;;
        esac
      fi
      if [ -n "$met" ]; then
        # platform: a product may link one that links it back, so a tree is followed once
        case "$seen" in
          *" $n "*) : ;;
          *) echo "$n $have kept beside $DEST: $d" >&2; seen="$seen$n "; printf '%s\n' "$n" >> "$tmp/queue" ;;
        esac
        continue
      fi
      [ "$d" != "$DEST" ] || deps_die "$1 needs $spec, and $DEST is $n ${have:-of no version}"
      [ -f "$d.stamp" ] || deps_die "$1 needs $spec at $d, which holds ${have:-something else} that this script did not put there"
    fi
    set -- "$@" "$spec"
  done < "$tmp/links"
  [ $# -gt 1 ] || return 0
  shift
  sh "$SELF/install-products.sh" --resolve "$@" > "$tmp/resolved" || deps_die "could not resolve $*"
  while read -r n t a <&3; do
    sh "$SELF/fetch_product_pkg.sh" --asset "$a" "$n" "$t" "${DEST%/*}/$n" < /dev/null > /dev/null 3<&- \
      || deps_die "could not put $n $t beside $DEST"
    # platform: replaced, or new: its links are this release's, so they are followed even if an older one's were
    seen="$seen$n "; printf '%s\n' "$n" >> "$tmp/queue"
  done 3< "$tmp/resolved"
}
with_deps() {
  [ -n "$DEPS" ] || return 0
  # platform: DEST is done; held on, its lock could deadlock two calls whose products link each other
  shipyard_lock_release "$DEST.lock"; locked=""
  sd=""; seen=" ${DEST##*/} "; : > "$tmp/queue"
  follow "$DEST"
  while IFS= read -r q <&4; do follow "${DEST%/*}/$q"; done 4< "$tmp/queue"
}

mkdir -p "$CACHE" "$(dirname "$DEST")"
DEST="$(cd "$(dirname "$DEST")" && pwd -P)/$(basename "$DEST")"
tmp=""; old=""; locked=""
cleanup() {
  if [ -n "$old" ] && [ -e "$old/dest" ] && [ ! -e "$DEST" ]; then mv "$old/dest" "$DEST"; fi
  rm -rf ${tmp:+"$tmp"} ${old:+"$old"}
  [ -z "$locked" ] || shipyard_lock_release "$DEST.lock"
  shipyard_cache_done
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
tmp="$(mktemp -d "$DEST.tmp.XXXXXX")"
shipyard_curl "$BASE/SHA256SUMS" "$tmp/SHA256SUMS" || {
  echo "fetch_product_pkg: could not fetch $BASE/SHA256SUMS: $shipyard_curl_why" >&2; exit 1; }
SHA="$(awk -v f="$ASSET" '$2 == f || $2 == "*" f { print $1 }' "$tmp/SHA256SUMS")"
case "$SHA" in
  *[!0123456789abcdef]*|'') echo "fetch_product_pkg: $ASSET is not listed (once) in $BASE/SHA256SUMS" >&2; exit 1 ;;
esac
[ "${#SHA}" -eq 64 ] || { echo "fetch_product_pkg: $ASSET is not listed (once) in $BASE/SHA256SUMS" >&2; exit 1; }
shipyard_lock_take "$DEST.lock" "${SHIPYARD_LOCK_WAIT:-900}" || {
  echo "fetch_product_pkg: $DEST.lock is still held after ${shipyard_lock_waited}s; remove it if no fetch of $DEST is running" >&2; exit 1; }
locked=1
stamp="$ID $VERSION $SHA"
if [ -d "$DEST" ] && [ "$(cat "$DEST.stamp" 2>/dev/null || :)" = "$stamp" ]; then
  echo "$ID $VERSION already extracted: $DEST" >&2
  with_deps
  printf '%s\n' "$DEST"; exit 0
fi
rm -f "$DEST.stamp"
shipyard_cache_use "${CACHE%/*}" "$VERSION" || exit 1
shipyard_cache_prune "${CACHE%/*}" "$VERSION"
shipyard_fetch_verified "$BASE/$ASSET" "$SHA" "$CACHE" "$ASSET" || {
  echo "fetch_product_pkg: could not fetch and verify $BASE/$ASSET${shipyard_fetch_why:+: $shipyard_fetch_why}" >&2; exit 1; }

sh "$SELF/pkg_read.sh" expand "$CACHE/$ASSET" "$tmp/expanded" || {
  echo "fetch_product_pkg: could not expand $CACHE/$ASSET" >&2; exit 1; }
sh "$SELF/pkg_read.sh" list "$tmp/expanded" "$ID" > "$tmp/members" || {
  echo "fetch_product_pkg: could not list the Payload of $ID" >&2; exit 1; }
ad="$(cut -f1 "$tmp/members" | sed 's|^\./||' | awk '{ n = split($0, c, "/") } c[n] ~ /^\._/ { print; exit }')"
[ -z "$ad" ] || { echo "fetch_product_pkg: $ID's Payload holds an AppleDouble member, $ad: a family pkg carries none" >&2; exit 1; }
sh "$SELF/pkg_read.sh" payload "$tmp/expanded" "$ID" "$tmp/payload" || {
  echo "fetch_product_pkg: could not unpack the Payload of $ID" >&2; exit 1; }
tree="$tmp/payload/usr/local/mavergreen/$SHORT"
[ -d "$tree" ] || { echo "fetch_product_pkg: $ID installs no usr/local/mavergreen/$SHORT" >&2; exit 1; }
if [ -e "$DEST" ] || [ -L "$DEST" ]; then old="$(mktemp -d "$DEST.old.XXXXXX")"; mv "$DEST" "$old/dest"; fi
mv "$tree" "$DEST" || { echo "fetch_product_pkg: could not move the tree to $DEST" >&2; exit 1; }
printf '%s\n' "$stamp" > "$DEST.stamp"
echo "$ID $VERSION extracted: $DEST" >&2
with_deps
printf '%s\n' "$DEST"
