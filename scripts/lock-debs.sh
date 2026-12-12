#!/bin/sh
# platform: host-agnostic
#   usage: lock-debs.sh [DIR] > DIR/packages.debs
#          Inside the build image's base image (as root), with shipyard's scripts mounted: print
#          packages.debs for DIR/packages.lock at the snapshot DIR/apt-snapshot names. DIR defaults to
#          the current directory. Exit 1 if the index lacks a locked version, 2 on bad usage.
#          Prints each locked version the base image lacks as "name=version pool-path sha256", from
#          the snapshot's signed index. Rerun whenever packages.lock or apt-snapshot moves.
# platform: apt verifies the snapshot's InRelease against Ubuntu's archive key; the SHA256s ride on it.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
[ $# -le 1 ] || { echo 'usage: lock-debs.sh [DIR]' >&2; exit 2; }
D="${1:-.}"
sh "$SELF/apt-sources.sh" "$(cat "$D/apt-snapshot")" "$SELF/apt-roots"
n=0; until apt-get update -qq --error-on=any >&2; do
  n=$((n + 1)); [ "$n" -lt 5 ] || exit 1; sleep $((n * 30))
done
while IFS= read -r entry; do
  name=${entry%%=*}; version=${entry#*=}
  [ "$(dpkg-query -W -f='${Version}' "$name" 2>/dev/null || :)" = "$version" ] && continue
  apt-cache show --no-all-versions "$entry" | awk -v e="$entry" '
    /^Filename: / { f = $2 } /^SHA256: / { s = $2 }
    END { if (f == "" || s == "") { print "lock-debs: no index record for " e > "/dev/stderr"; exit 1 }
          print e, f, s }'
done < "$D/packages.lock"
