#!/bin/sh
# platform: host-agnostic
# spec: tests/fetch_pinned_source.bats -- verify the pinned archive before publishing a fresh tree.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
usage() { echo "usage: fetch_pinned_source.sh REPO DIGEST SHA256 DEST | --url REPO DIGEST | --release-archive URL VERSION SHA256 TOP DEST" >&2; exit 2; }
ARCHIVE=0;URL_ONLY=0
if [ "${1:-}" = --release-archive ];then
  [ $# = 6 ] || usage
  ARCHIVE=1;shift
  URL=$1;REPO=$1;DIGEST=$2;SHA256=$3;TOP=$4;DEST=$5;NAME=release
  printf '%s\n' "$URL" | LC_ALL=C awk 'NR==1 && /^(https:\/\/[^\/@?#[:space:]]+\/[^?#[:space:]]+|file:\/\/\/[^?#[:space:]]+)$/ {ok=1} END{exit !(ok && NR==1)}' || usage
  for identity in "$DIGEST" "$TOP";do
    case "$identity" in ''|[!A-Za-z0-9]*|*[!A-Za-z0-9._+-]*)usage;;esac
  done
else
URL_ONLY=0
if [ "${1:-}" = --url ]; then URL_ONLY=1; shift; [ $# -eq 2 ] || usage; else [ $# -eq 4 ] || usage; fi
REPO=$1; DIGEST=$2
case "$REPO" in
  https://github.com/*/*) ;;
  *) echo "fetch_pinned_source: '$REPO' is not a GitHub repository URL (https://github.com/OWNER/NAME)" >&2; exit 2 ;;
esac
PATH_PART="${REPO#https://github.com/}"; PATH_PART="${PATH_PART%.git}"
OWNER="${PATH_PART%%/*}"; NAME="${PATH_PART#*/}"
valid_segment() {
  case "$1" in ''|.|..|*[!A-Za-z0-9._-]*) return 1 ;; esac
}
if ! valid_segment "$OWNER" || ! valid_segment "$NAME"; then
  echo "fetch_pinned_source: '$REPO' is not a GitHub repository URL (https://github.com/OWNER/NAME)" >&2
  exit 2
fi
case "$DIGEST" in
  *[!0-9a-f]*|'') echo "fetch_pinned_source: '$DIGEST' is not a commit (40 hex digits)" >&2; exit 2 ;;
esac
[ "${#DIGEST}" -eq 40 ] || { echo "fetch_pinned_source: '$DIGEST' is not a commit (40 hex digits)" >&2; exit 2; }
URL="${MAVERICKS_CODELOAD:-https://codeload.github.com}/$OWNER/$NAME/tar.gz/$DIGEST"
if [ "$URL_ONLY" = 1 ]; then echo "$URL"; exit 0; fi
SHA256=$3; DEST=$4
fi
case "$SHA256" in
  *[!0-9a-f]*|'') echo "fetch_pinned_source: '$SHA256' is not a SHA-256 (64 hex digits)" >&2; exit 2 ;;
esac
[ "${#SHA256}" -eq 64 ] || { echo "fetch_pinned_source: '$SHA256' is not a SHA-256 (64 hex digits)" >&2; exit 2; }
while [ "${DEST%/}" != "$DEST" ]; do DEST="${DEST%/}"; done
case "$DEST" in
  ''|.|..) echo "fetch_pinned_source: refusing DEST '$DEST'" >&2; exit 2 ;;
esac
. "$SELF/mavericks_fetch.sh"
CACHE="${MAVERICKS_SOURCE_CACHE:-$HOME/Library/Caches/mavericks-sources}"
if [ "$ARCHIVE" = 1 ];then cache_file=release-$SHA256.tar.gz
else TOP="$NAME-$DIGEST";cache_file=$TOP.tar.gz;fi
shipyard_fetch_verified "$URL" "$SHA256" "$CACHE" "$cache_file" || {
  echo "fetch_pinned_source: could not fetch and verify $URL${shipyard_fetch_why:+: $shipyard_fetch_why}" >&2; exit 1; }
mkdir -p "$(dirname "$DEST")"
tmp=""; old=""
cleanup() {  # whatever ends this: the old DEST back if the new one is not in place, then no temp dirs
  if [ -n "$old" ] && [ -e "$old/dest" ] && [ ! -e "$DEST" ]; then mv "$old/dest" "$DEST"; fi
  rm -rf "$tmp" ${old:+"$old"}
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
tmp="$(mktemp -d "$DEST.tmp.XXXXXX")"
tar xzf "$CACHE/$cache_file" -C "$tmp" || { echo "fetch_pinned_source: could not extract $CACHE/$cache_file" >&2; exit 1; }
[ "$(ls -A "$tmp")" = "$TOP" ] && [ -d "$tmp/$TOP" ] && [ ! -L "$tmp/$TOP" ] || {
  echo "fetch_pinned_source: $CACHE/$cache_file holds $(ls -A "$tmp" | tr '\n' ' ')rather than the one directory $TOP" >&2; exit 1; }
marker="$tmp/$TOP/.mavergreen-source"
if [ -e "$marker" ] || [ -L "$marker" ]; then
  echo "fetch_pinned_source: $TOP contains the reserved source marker .mavergreen-source" >&2
  exit 1
fi
if [ "$ARCHIVE" = 1 ];then
  printf 'release-archive %s %s %s\n' "$URL" "$DIGEST" "$SHA256" > "$marker"
else printf '%s %s %s\n' "$REPO" "$DIGEST" "$SHA256" > "$marker";fi
if [ -e "$DEST" ] || [ -L "$DEST" ]; then old="$(mktemp -d "$DEST.old.XXXXXX")"; mv "$DEST" "$old/dest"; fi
mv "$tmp/$TOP" "$DEST" || { echo "fetch_pinned_source: could not move the new tree to $DEST" >&2; exit 1; }
echo "src extracted ($NAME@$DIGEST): $DEST" >&2
