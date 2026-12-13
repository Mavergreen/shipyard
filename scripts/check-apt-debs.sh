#!/bin/sh
# platform: host-agnostic
#   usage: check-apt-debs.sh DIR
#          Does the Docker build context DIR install its locked Ubuntu packages by hash? DIR holds
#          Dockerfile, apt-snapshot, packages.lock and packages.debs (lock-debs.sh's output). Prints
#          each problem and exits 1; exit 0 silently when there are none; 2 on bad usage.
# spec: README.md "Linux build images" -- the image installs packages.lock's exact versions as .debs
#       checked against the SHA256s that Ubuntu's snapshot archive signs, never by the live archive's
#       index, which drops a locked version on its next update (2026-11-03 and 2026-11-07); any source
#       may serve the file (snapshot outages, 2026-11/12).
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
[ $# -eq 1 ] && [ -d "$1" ] || { echo 'usage: check-apt-debs.sh DIR' >&2; exit 2; }
D="$1"; fail=0
bad() { echo "check-apt-debs: $D: $*"; fail=1; }
for f in Dockerfile apt-snapshot packages.lock packages.debs; do
  [ -f "$D/$f" ] || { bad "no $f"; }
done
[ "$fail" = 0 ] || exit 1
grep -Eqx '[0-9]{8}T[0-9]{6}Z' "$D/apt-snapshot" \
  || bad "apt-snapshot is not one snapshot timestamp (YYYYMMDDTHHMMSSZ): $(cat "$D/apt-snapshot")"
# platform: mawk, Ubuntu 22.04's awk, has no {n} interval in a regex: it matched no line (2026-12-12).
grep -Evx '[^ =]+=[^ ]+ pool/[^ ]+\.deb [0-9a-f]{64}' "$D/packages.debs" \
  && bad "packages.debs has the lines above that are not 'name=version pool/....deb sha256'"
stale="$(cut -d' ' -f1 "$D/packages.debs" | while read -r e; do grep -qxF "$e" "$D/packages.lock" || echo "$e"; done)"
[ -z "$stale" ] || bad "packages.debs names versions packages.lock does not (rerun lock-debs.sh): $(echo $stale)"
grep -q 'apt-sources\.sh' "$D/Dockerfile" || bad "the Dockerfile does not point apt at the snapshot with apt-sources.sh"
grep -q 'fetch-debs\.sh' "$D/Dockerfile" || bad "the Dockerfile does not fetch the locked .debs by hash with fetch-debs.sh"
grep -Eq 'apt-get install .*\.deb' "$D/Dockerfile" || bad "the Dockerfile does not install the checked .debs"
grep -q 'apt-get update' "$D/Dockerfile" && bad "the Dockerfile reads an index; it must install only the checked .debs"
grep -iq 'Verify-Peer' "$D/Dockerfile" && bad "the Dockerfile turns off TLS peer verification"
for f in apt-sources.sh fetch-debs.sh "$SELF"/apt-roots/*.pem; do
  f=${f##*/}; src="$SELF/$f"; [ -f "$src" ] || src="$SELF/apt-roots/$f"
  [ ! -e "$D/$f" ] || cmp -s "$src" "$D/$f" || bad "$f differs from shipyard's (restage with stage-apt-debs.sh)"
done
exit "$fail"
