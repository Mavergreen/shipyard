#!/bin/sh
# platform: host-agnostic
# spec: scripts/cache-versions.sh -- a version cache keeps its 2 newest versions, any used within
#       MAVERGREEN_CACHE_DAYS days and any whose lock is held, and removes the rest.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/cache-versions-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
. "$here/../scripts/mavericks_fetch.sh"
. "$here/../scripts/cache-versions.sh"
unset MAVERGREEN_CACHE_DAYS

age() {   # $1 = path, $2 = its age in hours
  python3 -c 'import os,sys,time; t=time.time()-float(sys.argv[2])*3600; os.utime(sys.argv[1],(t,t))' "$1" "$2"
}
used() {   # $1 = version, $2 = hours since its last use
  mkdir -p "$C/$1"; : > "$C/$1/.last-used"; age "$C/$1/.last-used" "$2"
}
gone() { [ ! -e "$C/$1" ] || { echo "FAIL: $2: $1 was kept"; ls -la "$C"; exit 1; }; }
kept() { [ -d "$C/$1" ] || { echo "FAIL: $2: $1 was removed"; ls -la "$C"; exit 1; }; }

C="$w/a"
used v5 0; used v4 30; used v3 96; used v2 120; used v1 144; used v0 50
: > "$C/v2.lock"
: > "$C/v1.lock"; age "$C/v1.lock" 48
mkdir -p "$C/nostamp"; age "$C/nostamp" 240
: > "$C/archive.tar.gz"; age "$C/archive.tar.gz" 240
mkdir -p "$w/elsewhere"; ln -s "$w/elsewhere" "$C/linked"
mkdir -p "$C/odd name"; age "$C/odd name" 240
shipyard_cache_prune "$C" v5 2>"$w/err"
kept v5 "the version in use"
kept v4 "the second newest"
kept v0 "a version used 2 days ago"
gone v3 "a version unused for 4 days"
kept v2 "a version whose lock is held"
gone v1 "a version whose lock is two days stale"
gone nostamp "an unstamped directory 10 days old"
[ -f "$C/archive.tar.gz" ] || { echo "FAIL: a file beside the versions was removed"; exit 1; }
[ -L "$C/linked" ] && [ -d "$w/elsewhere" ] || { echo "FAIL: a symlink or its target was removed"; exit 1; }
kept "odd name" "a name no release tag has"
[ ! -e "$C/v1.lock" ] && [ ! -e "$C/v3.lock" ] && [ -e "$C/v2.lock" ] || { echo "FAIL: prune left or took the wrong locks"; ls -la "$C"; exit 1; }
grep -qF "cache: removing v3, unused for 3 days or more, from $C" "$w/err" || { echo "FAIL: prune does not say what it removed"; cat "$w/err"; exit 1; }

C="$w/b"
used v2 0; used v1 500
shipyard_cache_prune "$C" v2
kept v1 "the second of two versions, however old"

C="$w/c"
used v3 0; used v2 1; used v1 100
MAVERGREEN_CACHE_DAYS=5 shipyard_cache_prune "$C" v3
kept v1 "a version unused for 4 days when MAVERGREEN_CACHE_DAYS is 5"
shipyard_cache_prune "$C" v1
kept v1 "the version in use, however old its stamp"

C="$w/d"
shipyard_cache_use "$C" v9
[ -f "$C/v9/.last-used" ] && [ -e "$C/v9.lock" ] || { echo "FAIL: use stamps the version and holds its lock"; ls -la "$C" "$C/v9"; exit 1; }
shipyard_cache_done
[ ! -e "$C/v9.lock" ] || { echo "FAIL: done releases the lock"; exit 1; }
: > "$C/v9.lock"
_rc=0; SHIPYARD_LOCK_WAIT=1 shipyard_cache_use "$C" v9 2>"$w/err" || _rc=$?
[ "$_rc" = 1 ] && grep -qF "$C/v9.lock is still held after 1s" "$w/err" || { echo "FAIL: use waits for a held lock, then says so"; cat "$w/err"; exit 1; }
shipyard_cache_done
[ -e "$C/v9.lock" ] || { echo "FAIL: done released a lock it did not take"; exit 1; }

C="$w/none"
shipyard_cache_prune "$C" v1
echo "PASS: cache-versions"
