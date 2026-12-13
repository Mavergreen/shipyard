#!/bin/sh
# platform: host-agnostic
#   usage: . cache-versions.sh  (needs mavericks_fetch.sh's shipyard_lock_take sourced first)
#          A cache of release trees, PARENT/VERSION, one per version a build asked for. Without
#          eviction it only grows (24 GB of clang22 trees on one Mac, 2026-12-13).
#          shipyard_cache_use PARENT VERSION
#            Takes PARENT/VERSION.lock (waiting up to SHIPYARD_LOCK_WAIT seconds, default 900), stamps
#            PARENT/VERSION/.last-used, and holds the lock until shipyard_cache_done, so no prune
#            removes a version while it is being fetched or unpacked.
#          shipyard_cache_stamp PARENT VERSION
#            Stamps PARENT/VERSION/.last-used and takes no lock: for a run that reads several versions
#            and keeps none of them past its own end.
#          shipyard_cache_done
#            Releases the lock shipyard_cache_use took, if any; call it from an EXIT trap.
#          shipyard_cache_prune PARENT VERSION
#            Removes each other PARENT/<version> last used (.last-used, else the directory's own time)
#            MAVERGREEN_CACHE_DAYS days ago or more (default 3), keeping the 2 newest and any whose
#            lock is held. A lock older than a day is a killed run's, so it no longer keeps its version.
#            A failure to remove one is ignored: eviction never fails a fetch.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Caches evict"
# spec: tests/cache-versions-test.sh

shipyard_cache_held=""

shipyard_cache_use() {
  mkdir -p "$1/$2" || return 1
  shipyard_lock_take "$1/$2.lock" "${SHIPYARD_LOCK_WAIT:-900}" || {
    echo "cache: $1/$2.lock is still held after ${shipyard_lock_waited}s; remove it if no fetch of $2 is running" >&2
    return 1
  }
  shipyard_cache_held="$1/$2.lock"
  : > "$1/$2/.last-used"
}

shipyard_cache_stamp() {
  mkdir -p "$1/$2" && : > "$1/$2/.last-used"
}

shipyard_cache_done() {
  [ -z "$shipyard_cache_held" ] || rm -f "$shipyard_cache_held"
  shipyard_cache_held=""
}

shipyard_cache_prune() {
  _cp_days="${MAVERGREEN_CACHE_DAYS:-3}"
  case "$_cp_days" in ''|*[!0-9]*|0) _cp_days=3 ;; esac
  _cp_n=0; _cp_p="$1"; _cp_k="$2"
  # platform: ls -dt sorts newest first everywhere; version names hold no blanks (they are release tags)
  set --
  for _cp_d in "$_cp_p"/*; do
    [ -d "$_cp_d" ] && [ ! -L "$_cp_d" ] || continue
    case "${_cp_d##*/}" in *[!a-zA-Z0-9._-]*|.*) continue ;; esac
    if [ -f "$_cp_d/.last-used" ]; then set -- "$@" "$_cp_d/.last-used"; else set -- "$@" "$_cp_d"; fi
  done
  [ $# -gt 2 ] || return 0
  for _cp_t in $(ls -dt "$@" 2>/dev/null); do
    _cp_v="${_cp_t%/.last-used}"
    _cp_n=$((_cp_n + 1))
    [ "${_cp_v##*/}" != "$_cp_k" ] || continue
    [ "$_cp_n" -gt 2 ] || continue
    [ -n "$(find "$_cp_t" -prune -mtime +$((_cp_days - 1)) 2>/dev/null)" ] || continue
    if [ -e "$_cp_v.lock" ] && [ -z "$(find "$_cp_v.lock" -prune -mtime +0 2>/dev/null)" ]; then continue; fi
    rm -f "$_cp_v.lock"
    (set -C; : > "$_cp_v.lock") 2>/dev/null || continue
    echo "cache: removing ${_cp_v##*/}, unused for $_cp_days days or more, from $_cp_p" >&2
    rm -rf "$_cp_v" || :
    rm -f "$_cp_v.lock"
  done
}
