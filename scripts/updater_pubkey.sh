#!/bin/sh
# platform: host-agnostic -- stevedore reads the updater out of a pkg
#   usage: updater_pubkey.sh PKG   ->   SUPublicEDKey=<base64>
#                                       SUFeedURL=<url>
#          Prints the SUPublicEDKey and SUFeedURL of the Sparkle updater a .pkg installs -- what a
#          fresh install of it will trust, and where it will look for its next update. Read from the
#          updater app's own Info.plist inside the payload, not from the repo that built it: products
#          configure the key differently (updater/ed25519_key.pub, updater/updater/ed25519_key.pub,
#          ED_PUBKEY inline in CMake), and the pkg is what users actually install. Several updaters
#          are fine when they agree; when they disagree, which one a client runs is not ours to
#          guess, so this fails -- so does a pkg with no updater at all.
#          Exit 0 with an answer, 1 without one, 2 on usage.
# platform: uses `stevedore expand` on the gzip'd cpio Payload
#           that pkgbuild writes on both 10.9 and CI, so this runs unchanged on either.
# spec: tests/updater_pubkey.bats
set -eu
[ "$#" -eq 1 ] || { echo "usage: updater_pubkey.sh PKG" >&2; exit 2; }
PKG="$1"
T="$(mktemp -d "${TMPDIR:-/tmp}/updater_pubkey.XXXXXX")"; trap 'rm -rf "$T"' EXIT

STEVEDORE="$(sh "$(dirname "$0")/fetch_stevedore.sh")"
"$STEVEDORE" expand "$PKG" "$T/x" >/dev/null 2>&1 \
  || { echo "updater_pubkey: cannot expand $PKG as a pkg" >&2; exit 1; }
mkdir "$T/p"
payloads="$(find "$T/x" -type f -name Payload)"
while IFS= read -r payload; do
  [ -n "$payload" ] || continue
  ( cd "$T/p" && gunzip -c "$payload" | cpio -id '*.app/Contents/Info.plist' 2>/dev/null ) \
    || { echo "updater_pubkey: cannot read the payload $payload" >&2; exit 1; }
done <<EOF_PAYLOADS
$payloads
EOF_PAYLOADS

pairs="$(find "$T/p" -type f -path '*.app/Contents/Info.plist' | while IFS= read -r plist; do
  key="$("$STEVEDORE" plist get "$plist" SUPublicEDKey 2>/dev/null)" || continue
  feed="$("$STEVEDORE" plist get "$plist" SUFeedURL 2>/dev/null)" || feed=
  printf '%s\t%s\n' "$key" "$feed"
done | sort -u)"

case "$(printf '%s' "$pairs" | grep -c .)" in
  0) echo "updater_pubkey: no Sparkle updater (no app with SUPublicEDKey) in $PKG" >&2; exit 1 ;;
  1) printf '%s\n' "$pairs" | sed 's/^\([^	]*\)	\(.*\)$/SUPublicEDKey=\1\
SUFeedURL=\2/' ;;
  *) echo "updater_pubkey: the updaters in $PKG disagree about their key or feed:" >&2
     printf '%s\n' "$pairs" | sed 's/^/  /' >&2
     exit 1 ;;
esac
