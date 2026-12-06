#!/bin/sh
# platform: host-agnostic -- stevedore reads the updater out of a pkg
#   usage: updater_pubkey.sh [--classify] PKG   ->   SUPublicEDKey=<base64>
#                                                   SUFeedURL=<url>
#          Inspect the Sparkle updaters installed by PKG. All shipped updaters must agree.
#          Exit 0 with a key and feed, 1 without them, 2 on usage. With --classify, exit 3
#          when a readable package has no Sparkle updater.
# spec: tests/updater_pubkey.bats -- read the key and feed from the packaged apps.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
absent=1
if [ "${1:-}" = --classify ];then absent=3;shift;fi
[ "$#" -eq 1 ] || { echo 'usage: updater_pubkey.sh [--classify] PKG' >&2;exit 2; }
PKG=$1
T=$(mktemp -d "${TMPDIR:-/tmp}/updater_pubkey.XXXXXX");trap 'rm -rf "$T"' EXIT
fail() { printf 'updater_pubkey: %s\n' "$1" >&2;exit 1; }

STEVEDORE=$(sh "$SELF/fetch_stevedore.sh") || fail 'cannot locate stevedore'
"$STEVEDORE" expand "$PKG" "$T/x" >/dev/null 2>&1 || fail "cannot expand $PKG as a pkg"
sh "$SELF/pkg_read.sh" facts "$T/x" > "$T/package" || fail "cannot read component metadata in $PKG"
mkdir "$T/p"
find "$T/x" -name Payload > "$T/payloads" || fail "cannot enumerate payloads in $PKG"
number=0
while IFS= read -r payload;do
  [ -f "$payload" ] && [ ! -L "$payload" ] || fail "cannot read the payload $payload"
  component=${payload%/*}
  sh "$SELF/pkg_read.sh" facts "$component" > "$T/component" || fail "cannot read the payload $payload"
  identifier=$(awk '$1=="component" && $3=="version" {n++;print $2} END{exit n!=1}' "$T/component") ||
    fail "cannot identify the component for $payload"
  number=$((number+1))
  sh "$SELF/pkg_read.sh" payload "$component" "$identifier" "$T/p/$number" '*-updater.app' '*.app/Contents/Info.plist' ||
    fail "cannot read the payload $payload"
done < "$T/payloads"

find "$T/p" -name '*-updater.app' > "$T/apps" || fail "cannot enumerate updater apps in $PKG"
while IFS= read -r app;do
  [ -d "$app" ] && [ ! -L "$app" ] && [ -f "$app/Contents/Info.plist" ] || fail "incomplete Sparkle updater metadata in $PKG"
done < "$T/apps"
find "$T/p" -path '*.app/Contents/Info.plist' > "$T/plists" || fail "cannot enumerate updater plists in $PKG"
tab=$(printf '\t');cr=$(printf '\r');nl='
'
while IFS= read -r plist;do
  [ -f "$plist" ] && [ ! -L "$plist" ] && "$STEVEDORE" plist xml1 "$plist" > /dev/null || fail "cannot read $plist"
  key=$("$STEVEDORE" plist get "$plist" SUPublicEDKey 2>/dev/null) || key=
  feed=$("$STEVEDORE" plist get "$plist" SUFeedURL 2>/dev/null) || feed=
  # platform: Sparkle embeds helper apps without their own key or feed.
  case "$key:$feed:$plist" in
    ::*-updater.app/Contents/Info.plist) fail "incomplete Sparkle updater metadata in $PKG";;
    ::*) continue;;
  esac
  [ -n "$key" ] && [ -n "$feed" ] || fail "incomplete Sparkle updater metadata in $PKG"
  case "$key$feed" in *"$tab"*|*"$cr"*|*"$nl"*) fail "invalid Sparkle updater metadata in $PKG";;esac
  printf '%s\t%s\n' "$key" "$feed"
done < "$T/plists" > "$T/unsorted"
LC_ALL=C sort -u "$T/unsorted" > "$T/pairs" || fail "cannot collate Sparkle metadata in $PKG"

case "$(awk 'END{print NR}' "$T/pairs")" in
  0) echo "updater_pubkey: no Sparkle updater (no app with SUPublicEDKey) in $PKG" >&2;exit "$absent";;
  1) IFS="$tab" read -r key feed < "$T/pairs" || fail "cannot read Sparkle metadata in $PKG"
     printf 'SUPublicEDKey=%s\nSUFeedURL=%s\n' "$key" "$feed";;
  *) echo "updater_pubkey: the updaters in $PKG disagree about their key or feed:" >&2
     sed 's/^/  /' "$T/pairs" >&2
     exit 1;;
esac
