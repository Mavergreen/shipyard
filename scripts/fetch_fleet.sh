#!/bin/sh
# platform: host-agnostic
#   usage: fetch_fleet.sh PIN_DIR
#          Prints the path of a mavergreen-fleet at exactly the release PIN_DIR/version names (a bare
#          YYYYMMDD.N tag). PIN_DIR is shipyard's components/fleet. MAVERGREEN_FLEET, when set, is that
#          path instead, once its --version names the pin. On x86_64 Linux: the release's
#          fleet-V-linux-x86_64.tar.gz. On a Mac: an installed fleet at the pin
#          (MAVERGREEN_FLEET_INSTALLED, default /usr/local/mavergreen/bin/mavergreen-fleet), else the
#          release's fleet-V-macos-universal.tar.gz. An archive is verified against the release's
#          SHA256SUMS through mavericks_fetch.sh's shipyard_fetch_verified, unpacked once into
#          $MAVERGREEN_FLEET_CACHE (default ~/.cache/mavergreen-fleet)/V and kept. MAVERGREEN_FLEET_HOST
#          (linux or mac) replaces the host's own answer. Exit 1 on a failed fetch or a fleet at another
#          version, 2 on a usage error or a malformed pin.
set -eu
S="$(cd "$(dirname "$0")" && pwd)"
die() { echo "fetch_fleet: $*" >&2; exit 1; }
usage() { echo "fetch_fleet: $*" >&2; exit 2; }
[ $# -eq 1 ] && [ -d "$1" ] || usage "usage: fetch_fleet.sh PIN_DIR (a components/fleet directory)"
[ -f "$1/version" ] || usage "$1 has no version file"
V="$(tr -d ' \t\n' < "$1/version")"
case "$V" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].[0-9]*) ;; *) usage "$1/version holds '$V', not a fleet release tag (YYYYMMDD.N)" ;; esac
case "${V#*.}" in *[!0-9]*) usage "$1/version holds '$V', not a fleet release tag (YYYYMMDD.N)" ;; esac
at_pin() { [ -x "$1" ] && [ "$("$1" --version 2>/dev/null)" = "mavergreen-fleet $V" ]; }
if [ -n "${MAVERGREEN_FLEET:-}" ]; then
  at_pin "$MAVERGREEN_FLEET" || die "MAVERGREEN_FLEET $MAVERGREEN_FLEET reports '$("$MAVERGREEN_FLEET" --version 2>&1 || :)', not mavergreen-fleet $V"
  printf '%s\n' "$MAVERGREEN_FLEET"; exit 0
fi
host="${MAVERGREEN_FLEET_HOST:-}"
if [ -z "$host" ]; then
  case "$(uname -s)" in
    Linux)
      [ "$(uname -m)" = x86_64 ] || die "fleet publishes a Linux archive for x86_64 hosts only, not $(uname -m)"
      host=linux ;;
    Darwin) host=mac ;;
    *) die "fleet runs on Linux and on a Mac, not on $(uname -s)" ;;
  esac
fi
case "$host" in
  linux) asset="fleet-$V-linux-x86_64.tar.gz"; member="opt/mavergreen/fleet/bin/mavergreen-fleet" ;;
  mac)
    inst="${MAVERGREEN_FLEET_INSTALLED:-/usr/local/mavergreen/bin/mavergreen-fleet}"
    if at_pin "$inst"; then printf '%s\n' "$inst"; exit 0; fi
    asset="fleet-$V-macos-universal.tar.gz"; member="fleet-$V/bin/mavergreen-fleet" ;;
  *) usage "MAVERGREEN_FLEET_HOST is '$host', not linux or mac" ;;
esac
W="${MAVERGREEN_FLEET_CACHE:-$HOME/.cache/mavergreen-fleet}/$V"
bin="$W/$host/mavergreen-fleet"
if at_pin "$bin"; then printf '%s\n' "$bin"; exit 0; fi
. "$S/mavericks_fetch.sh"
BASE="${MAVERGREEN_RELEASES:-https://github.com}/Mavergreen/fleet/releases/download/$V"
sha="$(shipyard_release_sha "$BASE" "$asset")" || die "no verified digest for $asset"
shipyard_fetch_verified "$BASE/$asset" "$sha" "$W" "$asset" >&2 ||
  die "could not fetch and verify $BASE/$asset${shipyard_fetch_why:+: $shipyard_fetch_why}"
tmp="$(mktemp -d "$W/$host.tmp.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
tar -xzf "$W/$asset" -C "$tmp" "$member" || die "could not unpack $member from $asset"
at_pin "$tmp/$member" || die "$asset holds a mavergreen-fleet that reports '$("$tmp/$member" --version 2>&1 || :)', not $V"
mkdir -p "$W/$host"
mv -f "$tmp/$member" "$bin" || die "could not move the unpacked fleet to $bin"
printf '%s\n' "$bin"
