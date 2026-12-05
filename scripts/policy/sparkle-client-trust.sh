#!/bin/sh
# platform: host-agnostic
# spec: tests/assert_update_trusted.bats -- base trust on the key installed by the single readable live enclosure.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)"
. "$SELF/mavericks_fetch.sh"
. "$SELF/lib/sparkle-key-change.sh"

PKG=""; SIG=""; VERIFIER=""; PUBKEY=""; ALLOW_CHANGE=no; CHANGE_REASON=""
while [ $# -gt 0 ]; do
  case "$1" in
    --pkg) PKG="$2"; shift 2;;
    --signature) SIG="$2"; shift 2;;
    --verifier) VERIFIER="$2"; shift 2;;
    --pubkey) PUBKEY="$2"; shift 2;;
    --allow-key-change) ALLOW_CHANGE=yes; shift;;
    --key-change-reason) [ "$#" -ge 2 ] || { echo 'assert_update_trusted: --key-change-reason needs a value' >&2; exit 2; }; CHANGE_REASON=$2; shift 2;;
    *) echo "assert_update_trusted: unknown arg: $1" >&2; exit 2;;
  esac
done
shipyard_key_change_reason_valid "$ALLOW_CHANGE" "$CHANGE_REASON" || {
  echo 'assert_update_trusted: pass --allow-key-change and a public, nonblank, single-line --key-change-reason together' >&2
  exit 2
}
[ -n "$PKG" ] && [ -n "$SIG" ] && [ -n "$VERIFIER" ] \
  || { echo "assert_update_trusted: need --pkg --signature --verifier" >&2; exit 2; }

T="$(mktemp -d "${TMPDIR:-/tmp}/assert_update_trusted.XXXXXX")"; trap 'rm -rf "$T"' EXIT
say() { echo "assert_update_trusted: $*" >&2; }
field() { sed -n "s/^$1=//p" "$2"; }
retries() { grep '^shipyard_curl:' "$T/curl.err" >&2 || true; }
# spec: tests/assert_update_trusted.bats -- status 0 when SIG over PKG verifies against KEY, 1 when
#       it does not. An ed25519-verify that cannot check at all (exit 2: a malformed key or
#       signature) is neither answer, so that ends the run.
verifies() {
  set +e; "$VERIFIER" -p "$1" "$PKG" "$SIG" >/dev/null 2>"$T/verify.err"; rc=$?; set -e
  case "$rc" in
    0) return 0 ;;
    1) return 1 ;;
    *) say "could not check the signature (ed25519-verify exit $rc): $(cat "$T/verify.err")"; exit 1 ;;
  esac
}

package_status=0
sh "$SELF/updater_pubkey.sh" --classify "$PKG" > "$T/new" 2> "$T/package.err" || package_status=$?
case "$package_status" in
  0)
    [ -z "$PUBKEY" ] || { say "--pubkey is only for a package without a Sparkle updater"; exit 1; } ;;
  3)
    [ -n "$PUBKEY" ] || { say "$PKG has no Sparkle updater -- pass --pubkey <the key installed clients trust>"; exit 1; }
    verifies "$PUBKEY" && { say "ok -- signed by $PUBKEY, the key named by --pubkey"; exit 0; }
    say "the signature does not verify against $PUBKEY, the key named by --pubkey"
    exit 1 ;;
  *)
    cat "$T/package.err" >&2
    say "cannot determine the packaged updater in $PKG"
    exit 1 ;;
esac
NEW_KEY="$(field SUPublicEDKey "$T/new")"
FEED="$(field SUFeedURL "$T/new")"
[ -n "$FEED" ] || { say "the updater in $PKG names no SUFeedURL, so there is no live release to ask"; exit 1; }

# platform: a 404 is an answer ("no feed yet"), not a failure, and so is a missing file:// feed
#           (curl exit 37). curl reports HTTP 000 for file://.
set +e
shipyard_curl "$FEED" "$T/feed.xml" 2>"$T/curl.err"; rc=$?
set -e
code="$shipyard_curl_http"
if [ "$code" = 404 ] || [ "$rc" -eq 37 ]; then
  retries
  verifies "$NEW_KEY" && {
    say "ok -- first release (no live feed at $FEED): signed by $NEW_KEY, the key this pkg's updater ships"
    exit 0
  }
  say "first release, and the signature does not verify against $NEW_KEY -- the key this pkg's updater ships."
  say "SPARKLE_PRIVATE_KEY is not its private half, so every install would reject every update signed with it."
  exit 1
fi
if [ "$rc" -ne 0 ] || { [ "$code" != 200 ] && [ "$code" != 000 ]; }; then
  say "cannot read the live feed $FEED (curl exit $rc, HTTP $code): $(cat "$T/curl.err")"
  say "refusing to guess which key installed clients trust"
  exit 1
fi
retries

# platform: a stock Mavericks host supplies Python 2.7. Linux release jobs use Python 3.
if command -v python3 >/dev/null 2>&1; then
  xml_python=python3
elif command -v python >/dev/null 2>&1; then
  xml_python=python
else
  say 'cannot read the live XML feed without Python'
  exit 1
fi
URL="$("$xml_python" "$SELF/policy/sparkle-live-enclosure.py" "$T/feed.xml")" || {
  say "the live feed $FEED offers no unique readable enclosure -- cannot tell which key installed clients trust"
  exit 1
}
shipyard_curl "$URL" "$T/live.pkg" 2>"$T/curl.err" \
  || { say "cannot download the live release's pkg $URL ($shipyard_curl_why): $(cat "$T/curl.err")"; exit 1; }
retries
sh "$SELF/updater_pubkey.sh" "$T/live.pkg" > "$T/live" \
  || { say "the live release's pkg ($URL) has no readable Sparkle updater"; exit 1; }
LIVE_KEY="$(field SUPublicEDKey "$T/live")"

if verifies "$LIVE_KEY"; then
  if [ "$NEW_KEY" = "$LIVE_KEY" ]; then
    say "ok -- signed by $LIVE_KEY, the key installed updaters trust"
  else
    say "ok -- signed by $LIVE_KEY, the key installed updaters trust. This release moves them to $NEW_KEY:"
    say "sign the next release with ITS private key (change SPARKLE_PRIVATE_KEY once this one is published)"
  fi
  exit 0
fi
if [ "$ALLOW_CHANGE" = yes ]; then
  verifies "$NEW_KEY" \
    || { say "--allow-key-change, but the signature does not verify against $NEW_KEY (this pkg's key) either"; exit 1; }
  say "WARNING (--allow-key-change): signed by $NEW_KEY; clients on the live release trust $LIVE_KEY"
  say "and will not accept this update"
  say "Reason for hard key change: $CHANGE_REASON"
  exit 0
fi
say "installed updaters trust $LIVE_KEY (from the live release's pkg, $URL), and this signature does not"
say "verify against it: they would reject this update. Sign with that key; to move them to a new key,"
say "ship the new key in a release signed by the old one (a bridge). A hard switch requires --allow-key-change and --key-change-reason."
exit 1
