#!/bin/sh
# platform: host-agnostic
#   usage: guest-pin-fill.sh --base REF [PIN]
#          Writes the SHA-256 beside each version Renovate moved in PIN (default scripts/guest-images.pin,
#          relative to the checkout), so a bump needs no human to paste a hash. Refuses unless every commit
#          since the merge-base with REF is by renovate[bot] or mavergreen-pins-bot[bot]. Only a freebsd line
#          whose OS ARCH VERSION the merge-base's PIN lacks is written: its hash is read from that
#          release's CHECKSUM.SHA256, from the first of guest_freebsd_mirrors that serves it, and must name
#          the image exactly once. A line whose version did not move is never rewritten, so bytes upstream
#          swapped under a pinned version stay refused by the fetch, which checks the pinned hash alone.
#          Prints each line it wrote, one a line. Exit 0 done (perhaps nothing), 1 refused or a checksum
#          that cannot be read, 2 usage.
# spec: tests/guest-pin-fill-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
usage() { echo "usage: guest-pin-fill.sh --base REF [PIN]" >&2; exit 2; }
refuse() { echo "guest-pin-fill: $*" >&2; exit 1; }
BASE=""
while [ $# -gt 0 ]; do
  case "$1" in
    (--base) [ $# -ge 2 ] || usage; BASE=$2; shift 2 ;;
    (--*) usage ;;
    (*) break ;;
  esac
done
[ -n "$BASE" ] && [ $# -le 1 ] || usage
PIN="${1:-scripts/guest-images.pin}"
[ -f "$PIN" ] || refuse "no $PIN"
. "$SELF/guest-lib.sh"
. "$SELF/mavericks_fetch.sh"
mb=$(git merge-base "$BASE" HEAD 2>/dev/null) || refuse "no merge-base with $BASE"
git log --format='%an' "$mb..HEAD" > "${TMPDIR:-/tmp}/guest-pin-fill.$$" || refuse "cannot read the log since $BASE"
other=$(grep -vxF -e 'renovate[bot]' -e 'mavergreen-pins-bot[bot]' "${TMPDIR:-/tmp}/guest-pin-fill.$$" | head -1) || :
rm -f "${TMPDIR:-/tmp}/guest-pin-fill.$$"
[ -z "$other" ] || refuse "a commit since $BASE is by $other, not Renovate or the pins bot"
w="$(mktemp -d "${TMPDIR:-/tmp}/guest-pin-fill.XXXXXX")"
trap 'rm -rf "$w"' EXIT
git show "$mb:$PIN" > "$w/old" 2>/dev/null || : > "$w/old"
: > "$w/new"; : > "$w/wrote"
while IFS= read -r line || [ -n "$line" ]; do
  set -f; set -- $line; set +f
  if [ $# -ne 4 ] || [ "$1" != freebsd ] || [ -n "$(guest_pin_row "$w/old" "$1" "$2" "$3")" ]; then
    printf '%s\n' "$line" >> "$w/new"; continue
  fi
  os=$1 arch=$2 v=$3
  path="$(guest_freebsd_path "$v" "$arch")" || refuse "no FreeBSD image path for $arch"
  file="${path##*/}" sums=
  for m in $(guest_freebsd_mirrors); do
    sums="${m%/}/${path%/*}/CHECKSUM.SHA256"
    if shipyard_curl --quiet "$sums" "$w/sums"; then break; fi
    echo "guest-pin-fill: $sums: ${shipyard_curl_why:-unreadable}" >&2
    sums=
  done
  [ -n "$sums" ] || refuse "no mirror serves $v's CHECKSUM.SHA256 for $arch"
  n=$(grep -cF "SHA256 ($file) = " "$w/sums") || :
  [ "$n" = 1 ] || refuse "$sums names $file $n times, not once"
  sha=$(sed -n "s/^SHA256 ($file) = \([0-9a-f]\{64\}\)\$/\1/p" "$w/sums")
  [ "${#sha}" -eq 64 ] || refuse "$sums gives $file no SHA-256"
  printf '%s %s %s %s\n' "$os" "$arch" "$v" "$sha" >> "$w/new"
  printf '%s %s %s %s\n' "$os" "$arch" "$v" "$sha" >> "$w/wrote"
done < "$PIN"
cmp -s "$w/new" "$PIN" || cp "$w/new" "$PIN"
cat "$w/wrote"
