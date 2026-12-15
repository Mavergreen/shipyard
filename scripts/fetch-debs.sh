#!/bin/sh
# platform: host-agnostic
#   usage: fetch-debs.sh SNAPSHOT DEBS OUT
#          Inside an Ubuntu build image after apt-sources.sh: fetch every .deb DEBS lists
#          ("name=version pool-path sha256", lock-debs.sh's output) into OUT, each checked against its
#          locked SHA256. Exit 1 if any .deb has no source serving that hash, 2 on bad usage.
#          FETCH_DEBS_WAIT (default 30) is the base pause, in seconds, between rounds.
#          Sources, in order: the live archive's pool, Launchpad, the snapshot; a source that is down
#          or lacks the file is skipped, and all three are tried again in up to three rounds.
# platform: Launchpad keeps every published .deb; the live pool drops superseded ones; an old snapshot
#           timestamp can spend minutes per file failing (2026-12-10: 30 minutes on one).
set -eu
[ $# -eq 3 ] || { echo 'usage: fetch-debs.sh SNAPSHOT DEBS OUT' >&2; exit 2; }
helper=${FETCH_DEBS_HELPER:-/usr/lib/apt/apt-helper}  # tests substitute a fake
mkdir -p "$3"; chown _apt "$3" 2>/dev/null || :
while read -r entry path sum; do
  file=${path##*/}; got=; round=1
  while [ -z "$got" ] && [ "$round" -le 3 ]; do
    [ "$round" -eq 1 ] || sleep $((round * ${FETCH_DEBS_WAIT:-30}))
    for url in "http://archive.ubuntu.com/ubuntu/$path" \
               "https://launchpad.net/ubuntu/+archive/primary/+files/$file" \
               "https://snapshot.ubuntu.com/ubuntu/$1/$path"; do
      if out="$("$helper" -q download-file "$url" "$3/$file" "SHA256:$sum" 2>&1)"; then
        [ "$(sha256sum "$3/$file" | cut -d' ' -f1)" = "$sum" ] && { got=$url; break; }
        why="its sha256 is not the locked one"
      else
        why="$(printf '%s\n' "$out" | sed -n 's/^E: Failed to fetch [^ ]*  *//p' | tail -n 1)"
        [ -n "$why" ] || why="$(printf '%s\n' "$out" | grep . | tail -n 1)"
      fi
      rm -f "$3/$file"
      echo "fetch-debs: $entry: round $round: no matching file from $url (${why:-apt-helper failed, saying nothing})" >&2
    done
    round=$((round + 1))
  done
  [ -n "$got" ] || { echo "fetch-debs: $entry: no source serves sha256 $sum" >&2; exit 1; }
done < "$2"
echo "fetch-debs: $(wc -l < "$2" | tr -d ' ') locked .debs fetched and checked" >&2
