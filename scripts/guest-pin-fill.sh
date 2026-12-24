#!/bin/sh
# platform: host-agnostic
#   usage: guest-pin-fill.sh --base REF --repo OWNER/NAME [PIN]
#          Writes the SHA-256 beside each version Renovate moved in PIN (default scripts/guest-images.pin,
#          relative to the checkout), so a bump needs no human to paste a hash. Refuses unless GitHub says,
#          through its commits API (gh, with GH_TOKEN), that every commit since the merge-base with REF in
#          OWNER/NAME is authored by the account renovate[bot] or mavergreen-pins-bot[bot], committed by one of
#          them or by web-flow (GitHub's signer for API commits), and verified: a commit's author name is
#          whatever its maker typed, so the name alone vouches for nothing. Only a freebsd, netbsd or openbsd line
#          whose OS ARCH VERSION the merge-base's PIN lacks is written: its hash is read from that
#          release's CHECKSUM.SHA256, from the first of guest_freebsd_mirrors that serves it, and must name
#          the image exactly once. NetBSD publishes no SHA-256 and signs nothing, so a netbsd line's hash is
#          the image's own: it is fetched from the first of guest_netbsd_mirrors whose release SHA512 names it
#          once, must match that SHA512, and its SHA-256 is written; that pin is the trust anchor from then on.
#          An openbsd line's hash is read from that release's SHA256.sig, whose signature must verify with
#          the key the merge-base's own OpenBSD carries for it: guest.sh boots the merge-base's pinned openbsd
#          amd64 image (verified against its pinned hash), reads /etc/signify/openbsd-VV-base.pub, VV the new
#          version without its dot, which must be two lines, a comment and a key, and signify -V checks
#          SHA256.sig with it (SIGNIFY names the tool, else signify-openbsd: Debian's signify is a mail tool). A release whose key
#          that OpenBSD lacks (one more than a release ahead) is refused. GUEST_SH stands in for guest.sh.
#          A version that is not MAJOR.MINOR in digits is refused before it reaches
#          a URL or a pattern. A line whose version did not move is never rewritten, so bytes upstream
#          swapped under a pinned version stay refused by the fetch, which checks the pinned hash alone.
#          Prints each line it wrote, one a line. Exit 0 done (perhaps nothing), 1 refused or a checksum
#          that cannot be read, 2 usage.
# spec: tests/guest-pin-fill-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
usage() { echo "usage: guest-pin-fill.sh --base REF --repo OWNER/NAME [PIN]" >&2; exit 2; }
refuse() { echo "guest-pin-fill: $*" >&2; exit 1; }
BASE="" REPO=""
while [ $# -gt 0 ]; do
  case "$1" in
    (--base) [ $# -ge 2 ] || usage; BASE=$2; shift 2 ;;
    (--repo) [ $# -ge 2 ] || usage; REPO=$2; shift 2 ;;
    (--*) usage ;;
    (*) break ;;
  esac
done
[ -n "$BASE" ] && [ -n "$REPO" ] && [ $# -le 1 ] || usage
PIN="${1:-scripts/guest-images.pin}"
[ -f "$PIN" ] || refuse "no $PIN"
. "$SELF/guest-lib.sh"
. "$SELF/mavericks_fetch.sh"
mb=$(git merge-base "$BASE" HEAD 2>/dev/null) || refuse "no merge-base with $BASE"
w="$(mktemp -d "${TMPDIR:-/tmp}/guest-pin-fill.XXXXXX")"
trap 'rm -rf "$w"' EXIT
git rev-list "$mb..HEAD" > "$w/commits" || refuse "cannot list the commits since $BASE"
while IFS= read -r c; do
  who="$(gh api "repos/$REPO/commits/$c" --jq '"\(.author.login // "-") \(.committer.login // "-") \(.commit.verification.verified)"' 2> "$w/gh.err")" \
    || refuse "GitHub cannot say who made $c in $REPO: $(head -1 "$w/gh.err")"
  set -f; set -- $who; set +f
  # spec: tests/guest-pin-fill-test.sh -- author.login is matched from the author email, which anyone may
  #       type, and verified vouches for the committer's signature, so the committer counts too: Renovate's
  #       commits and an App's contents-API commits are committed by web-flow, GitHub's own signer
  #       (measured on Renovate's 248ca8b and e80811d in shipyard, 2026-12-23)
  case "$1" in ('renovate[bot]'|'mavergreen-pins-bot[bot]') a=1 ;; (*) a= ;; esac
  case "$2" in ('renovate[bot]'|'mavergreen-pins-bot[bot]'|web-flow) k=1 ;; (*) k= ;; esac
  [ -n "$a" ] && [ -n "$k" ] && [ "$3" = true ] \
    || refuse "commit $c since $BASE is authored by $1, committed by $2, verified $3: not a verified commit by Renovate or the pins bot"
done < "$w/commits"
git show "$mb:$PIN" > "$w/old" 2>/dev/null || : > "$w/old"
: > "$w/new"; : > "$w/wrote"
while IFS= read -r line || [ -n "$line" ]; do
  set -f; set -- $line; set +f
  if [ $# -ne 4 ] || { [ "$1" != freebsd ] && [ "$1" != netbsd ] && [ "$1" != openbsd ]; } || [ -n "$(guest_pin_row "$w/old" "$1" "$2" "$3")" ]; then
    printf '%s\n' "$line" >> "$w/new"; continue
  fi
  os=$1 arch=$2 v=$3
  if [ "$os" = netbsd ]; then
    path="$(guest_netbsd_path "$v" "$arch")" || refuse "no NetBSD image for $arch $v: a version is MAJOR.MINOR, the arch amd64 or arm64"
    file="${path##*/}" sha=
    for m in $(guest_netbsd_mirrors); do
      sums="${m%/}/${path%/*}/SHA512"
      shipyard_curl --quiet "$sums" "$w/sums" || { echo "guest-pin-fill: $sums: ${shipyard_curl_why:-unreadable}" >&2; continue; }
      n=$(grep -cF "SHA512 ($file) = " "$w/sums") || :
      [ "$n" = 1 ] || refuse "$sums names $file $n times, not once"
      want=$(sed -n "s/^SHA512 ($file) = \([0-9a-f]\{128\}\)\$/\1/p" "$w/sums")
      [ "${#want}" -eq 128 ] || refuse "$sums gives $file no SHA-512"
      shipyard_curl --quiet "${m%/}/$path" "$w/image" || refuse "${m%/}/$path: ${shipyard_curl_why:-unreadable}"
      if command -v sha512sum > /dev/null 2>&1; then got=$(sha512sum < "$w/image" | cut -c1-128); else got=$(shasum -a 512 < "$w/image" | cut -c1-128); fi
      [ "$got" = "$want" ] || refuse "${m%/}/$path does not match $sums"
      if command -v sha256sum > /dev/null 2>&1; then sha=$(sha256sum < "$w/image" | cut -c1-64); else sha=$(shasum -a 256 < "$w/image" | cut -c1-64); fi
      rm -f "$w/image"
      break
    done
    [ -n "$sha" ] || refuse "no mirror serves $v's SHA512 for $arch"
    printf '%s %s %s %s\n' "$os" "$arch" "$v" "$sha" >> "$w/new"
    printf '%s %s %s %s\n' "$os" "$arch" "$v" "$sha" >> "$w/wrote"
    continue
  fi
  if [ "$os" = openbsd ]; then
    path="$(guest_openbsd_path "$v" "$arch")" || refuse "no OpenBSD image for $arch $v: a version is MAJOR.MINOR, the arch amd64 or arm64"
    mirrors="$(guest_openbsd_mirrors)" list=SHA256.sig
    kname="openbsd-${v%.*}${v#*.}-base.pub"
    if [ ! -f "$w/$kname" ]; then
      # spec: https://man.openbsd.org/signify.1 -- each release's base set carries the next release's public
      #       key in /etc/signify, so the pinned release vouches for its successor's SHA256.sig: OpenBSD's own
      #       chain, rooted in the first pin, whose check claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md
      #       records ("OpenBSD's chain starts at the first pin", both arches' hashes)
      kv=$(awk '$1 == "openbsd" && $2 == "amd64" { v = $3 } END { print v }' "$w/old")
      [ -n "$kv" ] || refuse "no openbsd amd64 line at $BASE to take $kname from"
      rm -rf "$w/kws"; mkdir "$w/kws"
      printf 'f=/etc/signify/%s
[ -f "$f" ] || exit 3
cat "$f" > key
' "$kname" > "$w/key.sh"
      krc=0
      GUEST_IMAGES_PIN="$w/old" sh "${GUEST_SH:-$SELF/guest.sh}" run --os openbsd --arch amd64 --version "$kv" \
        --workspace "$w/kws" "$w/key.sh" > /dev/null 2> "$w/guest.err" || krc=$?
      [ "$krc" -ne 3 ] || refuse "OpenBSD $kv carries no /etc/signify/$kname: bump openbsd one release at a time"
      [ "$krc" -eq 0 ] || refuse "cannot boot OpenBSD $kv to read /etc/signify/$kname (exit $krc): $(tail -3 "$w/guest.err")"
      [ "$(wc -l < "$w/kws/key" | tr -d ' ')" = 2 ] && head -1 "$w/kws/key" | grep -q '^untrusted comment: ' \
        && sed -n 2p "$w/kws/key" | grep -Eqx '[A-Za-z0-9+/]{54,58}={0,2}' \
        || refuse "OpenBSD $kv's /etc/signify/$kname is not a comment line and a key line"
      cp "$w/kws/key" "$w/$kname"
    fi
  else
    path="$(guest_freebsd_path "$v" "$arch")" || refuse "no FreeBSD image for $arch $v: a version is MAJOR.MINOR, the arch amd64 or arm64"
    mirrors="$(guest_freebsd_mirrors)" list=CHECKSUM.SHA256
  fi
  file="${path##*/}" sums=
  for m in $mirrors; do
    sums="${m%/}/${path%/*}/$list"
    if shipyard_curl --quiet "$sums" "$w/sums"; then
      if [ "$os" = openbsd ]; then
        # platform: signify -V -e checks the signature over the checksum list and writes the list it vouches
        #           for, so the hash is read from signed text without fetching the image (-C would hash it)
        mv "$w/sums" "$w/sums.sig"
        "${SIGNIFY:-signify-openbsd}" -V -e -q -p "$w/$kname" -x "$w/sums.sig" -m "$w/sums" 2> "$w/sig.err" \
          || refuse "$sums does not verify with $kname: $(head -1 "$w/sig.err")"
      fi
      break
    fi
    echo "guest-pin-fill: $sums: ${shipyard_curl_why:-unreadable}" >&2
    sums=
  done
  [ -n "$sums" ] || refuse "no mirror serves $v's $list for $arch"
  n=$(grep -cF "SHA256 ($file) = " "$w/sums") || :
  [ "$n" = 1 ] || refuse "$sums names $file $n times, not once"
  sha=$(sed -n "s/^SHA256 ($file) = \([0-9a-f]\{64\}\)\$/\1/p" "$w/sums")
  [ "${#sha}" -eq 64 ] || refuse "$sums gives $file no SHA-256"
  printf '%s %s %s %s\n' "$os" "$arch" "$v" "$sha" >> "$w/new"
  printf '%s %s %s %s\n' "$os" "$arch" "$v" "$sha" >> "$w/wrote"
done < "$PIN"
cmp -s "$w/new" "$PIN" || cp "$w/new" "$PIN"
cat "$w/wrote"
