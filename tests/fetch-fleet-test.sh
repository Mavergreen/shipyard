#!/bin/sh
# platform: host-agnostic
#   usage: fetch-fleet-test.sh
# spec: scripts/fetch_fleet.sh header -- the pinned fleet release's archive for this host is fetched, verified
#       against the release's SHA256SUMS, unpacked once and kept; a Mac uses an installed fleet at the pin;
#       MAVERGREEN_FLEET is used as given once its --version matches. The release is a file:// fixture tree
#       (MAVERGREEN_RELEASES), so nothing reaches the network.
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/fetch-fleet-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
T=$(cd "$T" && pwd -P)
fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; [ ! -f "$T/err" ] || sed 's/^/    | /' "$T/err"; fails=$((fails + 1)); }
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -c1-64; }
unset MAVERGREEN_FLEET MAVERGREEN_FLEET_INSTALLED MAVERGREEN_FLEET_HOST
MAVERGREEN_FLEET_CACHE="$T/cache"; MAVERGREEN_RELEASES="file://$T/rel"
export MAVERGREEN_FLEET_CACHE MAVERGREEN_RELEASES

V=20991231.1
R="$T/rel/Mavergreen/fleet/releases/download/$V"
mkdir -p "$R" "$T/pin"
stub() {  # stub PATH VERSION: a mavergreen-fleet that reports VERSION
  mkdir -p "$(dirname "$1")"
  printf '#!/bin/sh\n[ "$1" = --version ] && echo "mavergreen-fleet %s" && exit 0\necho "ran $*"\n' "$2" >"$1"
  chmod +x "$1"
}
# spec: the release archives' own layouts (fleet 20261130.5): opt/mavergreen/fleet/bin on Linux,
#       fleet-V/bin in the macOS universal archive.
stub "$T/a/linux/opt/mavergreen/fleet/bin/mavergreen-fleet" "$V"
stub "$T/a/mac/fleet-$V/bin/mavergreen-fleet" "$V"
linux=fleet-$V-linux-x86_64.tar.gz mac=fleet-$V-macos-universal.tar.gz
pack() { (cd "$T/a/linux" && tar -czf "$R/$linux" opt) && (cd "$T/a/mac" && tar -czf "$R/$mac" "fleet-$V"); }
sums() { { printf '%s  %s\n' "$(sha "$R/$linux")" "$linux"; printf '%s  %s\n' "$(sha "$R/$mac")" "$mac"; } >"$R/SHA256SUMS"; }
pack; sums
printf '%s\n' "$V" >"$T/pin/version"
fetch() { rc=0; out=$(env "$@" sh "$ROOT/scripts/fetch_fleet.sh" "$T/pin" 2>"$T/err") || rc=$?; }

fetch MAVERGREEN_FLEET_HOST=linux
[ "$rc" = 0 ] && [ -x "$out" ] && [ "$("$out" --version)" = "mavergreen-fleet $V" ] &&
  pass 'the Linux archive is fetched, verified and unpacked to a mavergreen-fleet at the pin' ||
  fail "Linux fetch: exit $rc, printed '$out'"
first=$out
rm "$R/$linux"
fetch MAVERGREEN_FLEET_HOST=linux
[ "$rc" = 0 ] && [ "$out" = "$first" ] && pass 'an unpacked release is kept and reused without downloading again' ||
  fail "reuse: exit $rc, printed '$out', want $first"

rm -rf "$T/cache"; pack; sums
echo tampered >"$T/a/linux/opt/mavergreen/fleet/bin/extra"; pack
fetch MAVERGREEN_FLEET_HOST=linux
[ "$rc" = 1 ] && [ -z "$out" ] && pass 'an archive that does not match its SHA256SUMS digest fails' ||
  fail "digest mismatch: exit $rc, printed '$out', want 1"
rm "$T/a/linux/opt/mavergreen/fleet/bin/extra"

rm -rf "$T/cache"
stub "$T/a/linux/opt/mavergreen/fleet/bin/mavergreen-fleet" 20000101.1; pack; sums
fetch MAVERGREEN_FLEET_HOST=linux
[ "$rc" = 1 ] && [ -z "$out" ] && pass 'an archive whose fleet reports another version fails' ||
  fail "archive version mismatch: exit $rc, printed '$out', want 1"
stub "$T/a/linux/opt/mavergreen/fleet/bin/mavergreen-fleet" "$V"; pack; sums

rm -rf "$T/cache"
stub "$T/installed" "$V"
fetch MAVERGREEN_FLEET_HOST=mac MAVERGREEN_FLEET_INSTALLED="$T/installed"
[ "$rc" = 0 ] && [ "$out" = "$T/installed" ] && pass 'a Mac uses an installed fleet at the pin' ||
  fail "installed: exit $rc, printed '$out'"
stub "$T/installed" 20000101.1
fetch MAVERGREEN_FLEET_HOST=mac MAVERGREEN_FLEET_INSTALLED="$T/installed"
[ "$rc" = 0 ] && [ "$out" != "$T/installed" ] && [ "$("$out" --version)" = "mavergreen-fleet $V" ] &&
  pass 'a Mac whose installed fleet is another version fetches the universal archive' ||
  fail "mac fetch: exit $rc, printed '$out'"

stub "$T/given" "$V"
fetch MAVERGREEN_FLEET="$T/given"
[ "$rc" = 0 ] && [ "$out" = "$T/given" ] && pass 'MAVERGREEN_FLEET at the pin is used as given' ||
  fail "MAVERGREEN_FLEET: exit $rc, printed '$out'"
stub "$T/given" 20000101.1
fetch MAVERGREEN_FLEET="$T/given"
[ "$rc" = 1 ] && [ -z "$out" ] && grep -q 20000101.1 "$T/err" && pass 'MAVERGREEN_FLEET at another version fails, naming it' ||
  fail "MAVERGREEN_FLEET mismatch: exit $rc, printed '$out', want 1"

printf '%s && rm\n' "$V" >"$T/pin/version"
fetch MAVERGREEN_FLEET_HOST=linux
[ "$rc" = 2 ] && pass 'a malformed version pin is a usage error' || fail "malformed pin: exit $rc, want 2"
printf 'v%s\n' "$V" >"$T/pin/version"
fetch MAVERGREEN_FLEET_HOST=linux
[ "$rc" = 2 ] && pass 'a pin with a v is a usage error: fleet tags are bare YYYYMMDD.N' || fail "v pin: exit $rc, want 2"
rc=0; sh "$ROOT/scripts/fetch_fleet.sh" 2>/dev/null || rc=$?
[ "$rc" = 2 ] && pass 'no PIN_DIR is a usage error' || fail "no PIN_DIR: exit $rc, want 2"

[ "$fails" -eq 0 ] || { echo "fetch-fleet: $fails failed"; exit 1; }
echo "PASS: fetch-fleet"
