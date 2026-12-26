#!/bin/sh
# platform: host-agnostic
#   usage: shipyard_curl [--quiet|--progress-bar] URL OUT|-
#          shipyard_latest_tag REPO
#          shipyard_fetch_pinned URL SHA256 CACHE_DIR TARBALL_NAME [tar-member...]
#          shipyard_release_sha RELEASE_URL ASSET
#          shipyard_fetch_verified URL SHA256 CACHE_DIR TARBALL_NAME
#          shipyard_fetch_verified_any SHA256 DEST URL...
#          shipyard_fetch_extract URL SHA256 CACHE_DIR TARBALL_NAME [tar-member...]
#          shipyard_fetch_publish CACHE_DIR EXTRACT_DIR
#          shipyard_lock_take LOCK SECONDS
#          shipyard_lock_release LOCK
#          Sourced POSIX-sh helpers for the fetch scripts. SOURCE it, don't execute it.
#          shipyard_curl downloads URL to its own OUT.part.XXXXXX (mktemp, so concurrent fetches of one OUT
#          never share a file) and renames it to OUT only when an attempt succeeds;
#          with OUT "-" it prints the body on stdout, once, after the attempt that succeeded. It
#          retries a transient failure -- curl exits 6, 7, 16, 18, 28, 35, 52, 55, 56 and 92, and any
#          HTTP status but 2xx, 3xx and a 4xx other than 408 and 429 -- from scratch at URL itself, so
#          with Cache-Control: no-cache, so a redirect to a signed link that expired is followed afresh,
#          up to SHIPYARD_FETCH_TRIES attempts (default 7), waiting 2, 4, 8, 16, 32, then 60s between them,
#          one stderr line per retry and one when it gives up. A 429 waits instead the final response's
#          Retry-After seconds (1 to 300; a date is not read), else 15, 30, 60, 120, 240, then 300s. Any other failure, a 404 or 403 say, is not
#          retried. On failure it returns non-zero (the last curl exit status when an attempt failed)
#          and leaves no OUT.part.XXXXXX. The last attempt's HTTP code (000 for file://) is in
#          $shipyard_curl_http, which is empty when no attempt ran; why it failed, "curl exit N, HTTP
#          NNN", then ", at URL" (no query) when a redirect led elsewhere, is in $shipyard_curl_why, which is empty
#          after a success. Each attempt fails a transfer
#          slower than 1KB/s for 60s. --quiet drops curl's own error line; --progress-bar shows
#          curl's progress bar. SHIPYARD_FETCH_BACKOFF=0 skips the waits (test-only).
#          shipyard_release_sha prints ASSET's SHA-256 from RELEASE_URL/SHA256SUMS, fetched afresh on every call, so
#          a Mavergreen release's own published digest, never one committed beside a pin, is what verifies it. It
#          returns 1, saying why on stderr, when SHA256SUMS cannot be fetched or does not list ASSET exactly once
#          (a "*"-prefixed binary-mode name counts): an asset the file does not cover is never reported verified.
#          shipyard_fetch_verified downloads URL through shipyard_curl to a unique mktemp file,
#          CACHE_DIR/.TARBALL_NAME.XXXXXX, verifies it there against
#          SHA256, and only then publishes it as CACHE_DIR/TARBALL_NAME, so concurrent fetches never see a
#          half-written tarball; a TARBALL_NAME a concurrent fetch published meanwhile, with the same bytes,
#          is kept rather than replaced, so a caller copying it never sees it change under it. A TARBALL_NAME already in CACHE_DIR is verified in place and not downloaded.
#          On a failed download or a checksum mismatch it returns non-zero, says which SHA-256 it
#          got, and deletes only the file it checked, so the next run downloads again -- independent of the
#          caller's `set -e` state, since this is a supply-chain integrity boundary. A mismatch is
#          never retried. After a failed download, and only then, $shipyard_fetch_why holds
#          shipyard_curl's $shipyard_curl_why, for the caller to name the cause.
#          shipyard_fetch_verified_any is shipyard_fetch_verified of DEST (its directory and name) from each URL
#          in turn under the one SHA256, stopping at the first that verifies; a URL whose download fails or
#          whose file is not SHA256 gets one stderr line naming it, and the next is tried, so a mirror serving
#          the wrong file never wins. When none verifies it returns 1 with a line naming every URL, and
#          $shipyard_fetch_why holds the last URL's cause. It returns 2 on a usage error.
#          shipyard_fetch_extract is shipyard_fetch_verified plus an extract into a fresh CACHE_DIR/.mav-extract.XXXXXX;
#          it prints that directory's path, and on failure returns 1 and leaves no directory behind. A failed
#          download it reports itself, with its cause, since it runs in the caller's command substitution.
#          The caller may post-process the extract before publishing it.
#          shipyard_fetch_publish moves each top-level entry of EXTRACT_DIR to CACHE_DIR/<name> only if that path
#          does not exist yet (a present entry is a concurrent publisher's complete copy), under a
#          lock file CACHE_DIR/.mav-publish.lock (shipyard_lock_take), then removes EXTRACT_DIR. It waits for the lock once
#          a second for up to 120 tries, then returns 1 naming the lock. SHIPYARD_FETCH_LOCK_TRIES
#          overrides the 120 (test-only).
#          shipyard_fetch_pinned is extract-then-publish, the skeleton the fetch scripts share: the caller owns
#          the sentinel guard (call it only when the target is absent), any post-processing, and the final
#          path echo. Idempotent: the tarball is cached and only downloaded once. It does NOT extract after
#          a failed verification. A CACHE_DIR entry therefore appears only when complete, so an extract that
#          fails or is interrupted never leaves a partial tree for a caller to trust.
#          A tar member is extracted only as spelled in the archive (GNU tar is strict): pass "./x" for an archive whose members are "./x/...".
#          shipyard_latest_tag prints the tag https://github.com/Mavergreen/REPO/releases/latest redirects to,
#          read from the redirect's Location with no API call. MAVERGREEN_RELEASES replaces https://github.com;
#          a file:// root is read as ROOT/Mavergreen/REPO/releases/latest, one line holding the tag.
#          The https read retries like shipyard_curl (same curl exits and HTTP statuses, the same tries and waits, a 429's too) and
#          gives up after 60s per attempt. It returns 1 when the tag is empty or cannot be found.
#          shipyard_lock_take holds LOCK, a regular file, once this call creates it; it tries again once a
#          second for up to SECONDS seconds, then returns 1. $shipyard_lock_waited is the seconds it waited.
#          Anything already at LOCK, a directory an older shipyard left say, is held.
#          shipyard_lock_release LOCK removes it. A holder that is killed leaves LOCK behind.
shipyard_curl_http=""
shipyard_curl_why=""
shipyard_fetch_why=""

# platform: uutils mkdir (Ubuntu 26.04, where ubuntu-latest can land) let 6 of 200 racers win, so mkdir
#           is no mutex; the shell's own noclobber create is open(O_CREAT|O_EXCL) in dash, bash 3.2 and 5.x.
shipyard_lock_take() {
  shipyard_lock_waited=0
  until (set -C; : > "$1") 2>/dev/null; do
    [ "$shipyard_lock_waited" -lt "$2" ] || return 1
    sleep 1
    shipyard_lock_waited=$((shipyard_lock_waited + 1))
  done
}

shipyard_lock_release() {
  rm -f "$1"
}

_shipyard_transient_exit() {
  case "$1" in 6|7|16|18|28|35|52|55|56|92) return 0 ;; esac
  return 1
}

_shipyard_transient_http() {
  case "$1" in 408|429) return 0 ;; [1-4][0-9][0-9]) return 1 ;; esac
  return 0
}

_shipyard_retry_start() {
  _sr_n=1; _sr_wait=2; _sr_429=15; _sr_tries="${SHIPYARD_FETCH_TRIES:-7}"
}

# spec: tests/mavericks_fetch.bats "a 429 waits the seconds its Retry-After gives" -- a 429 is a rate limit,
#       which the 2s schedule outlasts in about 2 minutes (QUEUE 354): it waits the final response's
#       Retry-After seconds, 1 to 300, else 15s doubling to 300s. Sets _sr_this and _sr_note.
_shipyard_429_wait() {
  _sr_ra="$(awk '{ sub(/\r$/, "") } /^HTTP\// { ra = "" }
    tolower($0) ~ /^retry-after:/ { v = substr($0, index($0, ":") + 1); gsub(/^[ \t]+|[ \t]+$/, "", v); ra = v }
    END { if (ra ~ /^[0-9]+$/ && length(ra) < 10) print ra + 0 }' "$1" 2>/dev/null)"
  if [ -n "$_sr_ra" ]; then
    _sr_note=", Retry-After ${_sr_ra}s"; _sr_this=$_sr_ra
    [ "$_sr_this" -ge 1 ] || _sr_this=1
    [ "$_sr_this" -le 300 ] || _sr_this=300
  else
    _sr_note=; _sr_this=$_sr_429
    _sr_429=$((_sr_429 * 2))
    [ "$_sr_429" -le 300 ] || _sr_429=300
  fi
}

# spec: tests/mavericks_fetch.bats "a Retry-After on a 503 is not a 429" -- _shipyard_retry_next WHO URL WHY [SECONDS]:
#       SECONDS, a 429's wait, leaves the 2s schedule where it was.
_shipyard_retry_next() {
  if [ "$_sr_n" -ge "$_sr_tries" ]; then
    echo "$1: $2: $3; giving up after $_sr_n tries" >&2
    return 1
  fi
  _sr_s="${4:-$_sr_wait}"
  echo "$1: $2: $3; retry $_sr_n of $_sr_tries in ${_sr_s}s" >&2
  [ "${SHIPYARD_FETCH_BACKOFF:-}" = 0 ] || sleep "$_sr_s"
  _sr_n=$((_sr_n + 1))
  [ -n "${4:-}" ] && return 0
  _sr_wait=$((_sr_wait * 2))
  [ "$_sr_wait" -le 60 ] || _sr_wait=60
}

_shipyard_curl_to() {
  while :; do
    _sc_rc=0
    _sc_part="$(mktemp "$2.part.XXXXXX")" || { shipyard_curl_why="cannot create $2.part.XXXXXX"; return 1; }
    _sc_hdr="$(mktemp "$2.hdr.XXXXXX")" || { rm -f "$_sc_part"; shipyard_curl_why="cannot create $2.hdr.XXXXXX"; return 1; }
    _sc_w="$(curl -fL $_sc_show --connect-timeout 20 --speed-limit 1024 --speed-time 60 \
      -H 'Cache-Control: no-cache' -D "$_sc_hdr" -w '%{http_code} %{url_effective}' -o "$_sc_part" "$1")" || _sc_rc=$?
    shipyard_curl_http="${_sc_w%% *}"; _sc_at="${_sc_w#* }"
    _sc_at="${_sc_at%%\?*}"
    [ "$_sc_at" != "$_sc_w" ] && [ "$_sc_at" != "$1" ] || _sc_at=""
    _sr_this=; _sr_note=
    [ "$_sc_rc" -ne 22 ] || [ "$shipyard_curl_http" != 429 ] || _shipyard_429_wait "$_sc_hdr"
    rm -f "$_sc_hdr"
    if [ "$_sc_rc" -eq 0 ]; then
      mv -f "$_sc_part" "$2" && { shipyard_curl_why=; return 0; }
      rm -f "$_sc_part"; shipyard_curl_why="cannot move the download to $2"; return 1
    fi
    rm -f "$_sc_part"
    shipyard_curl_why="curl exit $_sc_rc, HTTP ${shipyard_curl_http:-000}${_sc_at:+, at $_sc_at}"
    if [ "$_sc_rc" -eq 22 ]; then
      _shipyard_transient_http "$shipyard_curl_http" || return "$_sc_rc"
      _sc_why="HTTP $shipyard_curl_http$_sr_note"
    else
      _shipyard_transient_exit "$_sc_rc" || return "$_sc_rc"
      _sc_why="curl exit $_sc_rc"
    fi
    _shipyard_retry_next shipyard_curl "$1" "$_sc_why" $_sr_this || return "$_sc_rc"
  done
}

shipyard_curl() {
  shipyard_curl_http=
  shipyard_curl_why=
  _sc_show=-sS
  case "${1:-}" in
    --quiet) _sc_show=-s; shift ;;
    --progress-bar) _sc_show=--progress-bar; shift ;;
  esac
  [ "$#" -eq 2 ] && [ -n "$1" ] && [ -n "$2" ] \
    || { shipyard_curl_why="usage error"; echo "usage: shipyard_curl [--quiet|--progress-bar] URL OUT|-" >&2; return 2; }
  _shipyard_retry_start
  case "$_sr_tries" in
    ''|*[!0-9]*|0) shipyard_curl_why="bad SHIPYARD_FETCH_TRIES"
      echo "shipyard_curl: SHIPYARD_FETCH_TRIES must be a positive integer, not '$_sr_tries'" >&2; return 2 ;;
  esac
  if [ "$2" != - ]; then
    _shipyard_curl_to "$1" "$2" || return $?
    return 0
  fi
  _sc_tmp="$(mktemp "${TMPDIR:-/tmp}/shipyard_curl.XXXXXX")" || { shipyard_curl_why="cannot create a temporary file"; return 1; }
  _sc_out=0
  _shipyard_curl_to "$1" "$_sc_tmp" || _sc_out=$?
  [ "$_sc_out" -ne 0 ] || cat "$_sc_tmp" || { _sc_out=1; shipyard_curl_why="cannot print the download"; }
  rm -f "$_sc_tmp"
  return "$_sc_out"
}

shipyard_release_sha() {
  _rs_t="$(mktemp "${TMPDIR:-/tmp}/shipyard_sums.XXXXXX")" || return 1
  shipyard_curl --quiet "$1/SHA256SUMS" "$_rs_t" || {
    rm -f "$_rs_t"; echo "shipyard_fetch: could not fetch $1/SHA256SUMS: $shipyard_curl_why" >&2; return 1; }
  _rs_sha="$(awk -v f="$2" '$2 == f || $2 == "*" f { print $1 }' "$_rs_t")"
  rm -f "$_rs_t"
  case "$_rs_sha" in
    *[!0123456789abcdef]*|'') echo "shipyard_fetch: $2 is not listed (once) in $1/SHA256SUMS" >&2; return 1 ;;
  esac
  [ "${#_rs_sha}" -eq 64 ] || { echo "shipyard_fetch: $2 is not listed (once) in $1/SHA256SUMS" >&2; return 1; }
  printf '%s\n' "$_rs_sha"
}

shipyard_fetch_verified() {
  _url=$1; _sha=$2; _cache=$3; _tarball=$4
  shipyard_fetch_why=
  mkdir -p "$_cache" || return 1
  _tb="$_cache/$_tarball"
  _chk="$_tb"
  if [ ! -f "$_tb" ]; then
    # platform: mktemp gives every call its own file, so concurrent downloads (even subshells of one
    #           shell, which share $$) never interleave into one file
    _chk="$(mktemp "$_cache/.$_tarball.XXXXXX")" || return 1
    if [ "${MAVERGREEN_PROGRESS:-}" != 1 ]; then
      shipyard_curl --quiet "$_url" "$_chk" || { shipyard_fetch_why=$shipyard_curl_why; rm -f "$_chk"; return 1; }
    elif [ -t 2 ]; then
      shipyard_curl --progress-bar "$_url" "$_chk" || { shipyard_fetch_why=$shipyard_curl_why; rm -f "$_chk"; return 1; }
    else
      echo "shipyard_fetch: downloading $_tarball" >&2
      shipyard_curl "$_url" "$_chk" || { shipyard_fetch_why=$shipyard_curl_why; rm -f "$_chk"; return 1; }
      echo "shipyard_fetch: downloaded $_tarball" >&2
    fi
  fi
  # platform: 10.9 and macOS have shasum (perl); a Linux without perl has only coreutils' sha256sum,
  #           whose -c prints the same "FILE: OK"; with neither, say so rather than report a mismatch.
  if command -v shasum >/dev/null 2>&1; then _hash="shasum -a 256"
  elif command -v sha256sum >/dev/null 2>&1; then _hash=sha256sum
  else echo "shipyard_fetch: no SHA-256 tool (shasum or sha256sum) to verify $_tarball" >&2; rm -f "$_chk"; return 1
  fi
  if [ "${MAVERGREEN_PROGRESS:-}" = 1 ]; then
    _vout="$(printf '%s  %s\n' "$_sha" "$_chk" | $_hash -c - 2>&1)" && _vok=1 || { _vok=0; printf '%s\n' "$_vout" >&2; }
  else
    echo "$_sha  $_chk" | $_hash -c - >&2 && _vok=1 || _vok=0
  fi
  [ "$_vok" -eq 1 ] || {
    echo "shipyard_fetch: $_tb ($_url) is sha256 $($_hash < "$_chk" | cut -c1-64), not the pinned $_sha" >&2
    rm -f "$_chk"; return 1; }
  [ "${MAVERGREEN_PROGRESS:-}" != 1 ] || echo "shipyard_fetch: verified $_tarball" >&2
  [ "$_chk" != "$_tb" ] || return 0
  # spec: tests/mavericks_fetch.bats -- publish without replacing: a concurrent fetch may have published
  #       the same verified bytes first, and a caller copying that file must not see it replaced (GNU cp
  #       9.4 refuses one "replaced while being copied", QUEUE 364); ln is atomic and never replaces, and
  #       a file there that differs from the one just verified is replaced
  if ln "$_chk" "$_tb" 2>/dev/null || { [ -f "$_tb" ] && cmp -s "$_chk" "$_tb"; }; then
    rm -f "$_chk"
  else
    mv -f "$_chk" "$_tb" || { rm -f "$_chk"; return 1; }
  fi
}

shipyard_fetch_verified_any() {
  [ "$#" -ge 3 ] && [ -n "$1" ] && [ -n "$2" ] || {
    shipyard_fetch_why="usage error"; echo "usage: shipyard_fetch_verified_any SHA256 DEST URL..." >&2; return 2; }
  _fa_sha=$1; _fa_dest=$2; shift 2
  _fa_dir="$(dirname "$_fa_dest")"; _fa_name="$(basename "$_fa_dest")"
  _fa_why=; _fa_tried=
  for _fa_url do
    if shipyard_fetch_verified "$_fa_url" "$_fa_sha" "$_fa_dir" "$_fa_name"; then
      shipyard_fetch_why=; return 0
    fi
    _fa_why="${shipyard_fetch_why:-it did not verify}"
    _fa_tried="$_fa_tried $_fa_url"
    echo "shipyard_fetch: $_fa_url: $_fa_why" >&2
  done
  shipyard_fetch_why=$_fa_why
  echo "shipyard_fetch: no URL gave $_fa_name with sha256 $_fa_sha; tried$_fa_tried" >&2
  return 1
}

shipyard_fetch_extract() {
  _url=$1; _sha=$2; _cache=$3; _tarball=$4; shift 4   # remaining args: tar members
  shipyard_fetch_verified "$_url" "$_sha" "$_cache" "$_tarball" || {
    [ -z "$shipyard_fetch_why" ] || echo "shipyard_fetch: could not fetch $_url: $shipyard_fetch_why" >&2
    return 1; }
  _x="$(mktemp -d "$_cache/.mav-extract.XXXXXX")" || return 1
  [ "${MAVERGREEN_PROGRESS:-}" != 1 ] || echo "shipyard_fetch: unpacking $_tarball" >&2
  tar xf "$_cache/$_tarball" -C "$_x" "$@" || { rm -rf "$_x"; return 1; }
  echo "$_x"
}

shipyard_fetch_publish() {
  _cache=$1; _x=$2
  [ -n "$_x" ] && [ -d "$_x" ] || return 1
  _lock="$_cache/.mav-publish.lock"
  for _e in "$_x"/* "$_x"/.[!.]* "$_x"/..?*; do
    [ -e "$_e" ] || [ -h "$_e" ] || continue   # an unmatched glob stays literal
    _d="$_cache/${_e##*/}"
    shipyard_lock_take "$_lock" "$((${SHIPYARD_FETCH_LOCK_TRIES:-120} - 1))" || {
      echo "shipyard_fetch: $_lock held for ${SHIPYARD_FETCH_LOCK_TRIES:-120}s -- remove it if no fetch is running" >&2
      rm -rf "$_x"; return 1; }
    # platform: mv onto an existing directory moves INTO it. Both callers fetch only when their
    #           target is absent, so a present entry is a concurrent publisher's complete copy: keep it.
    #           The `||` chain keeps a failing mv from tripping the caller's `set -e` while the lock is held.
    _rc=0
    [ -e "$_d" ] || [ -h "$_d" ] || mv "$_e" "$_d" || _rc=1
    shipyard_lock_release "$_lock"
    [ "$_rc" -eq 0 ] || { rm -rf "$_x"; return 1; }
  done
  rm -rf "$_x"
}

shipyard_fetch_pinned() {
  _px="$(shipyard_fetch_extract "$@")" && shipyard_fetch_publish "$3" "$_px"
}

shipyard_latest_tag() {
  _lt_root="${MAVERGREEN_RELEASES:-https://github.com}"
  _lt_url="$_lt_root/Mavergreen/$1/releases/latest"
  case "$_lt_root" in
    file://*) _lt_tag="$(head -n 1 "${_lt_url#file://}" 2>/dev/null)" || _lt_tag="" ;;
    *) _lt_loc=""; _lt_http=""
       _shipyard_retry_start
       while :; do
         _lt_rc=0; _sr_this=; _sr_note=
         _lt_hdr="$(mktemp "${TMPDIR:-/tmp}/shipyard_latest.XXXXXX")" || break
         _lt_loc="$(curl -sS --connect-timeout 20 --max-time 60 -D "$_lt_hdr" -o /dev/null -w '%{http_code} %{redirect_url}' "$_lt_url")" || _lt_rc=$?
         _lt_http="${_lt_loc%% *}"; _lt_loc="${_lt_loc#* }"
         [ "$_lt_rc" -ne 0 ] || [ "$_lt_http" != 429 ] || _shipyard_429_wait "$_lt_hdr"
         rm -f "$_lt_hdr"
         if [ "$_lt_rc" -eq 0 ]; then
           _shipyard_transient_http "$_lt_http" || break
           _lt_why="HTTP $_lt_http$_sr_note"
         else
           _shipyard_transient_exit "$_lt_rc" || break
           _lt_why="curl exit $_lt_rc"
         fi
         _lt_loc=""
         _shipyard_retry_next shipyard_latest_tag "$_lt_url" "$_lt_why" $_sr_this || break
       done
       _lt_tag="${_lt_loc##*/releases/tag/}"
       [ "$_lt_tag" != "$_lt_loc" ] || _lt_tag="" ;;
  esac
  case "$_lt_tag" in
    ''|*[!A-Za-z0-9._+-]*) echo "shipyard_latest_tag: no latest release tag for $1 at $_lt_url${_lt_http:+ (curl exit $_lt_rc, HTTP $_lt_http)}" >&2; return 1 ;;
  esac
  printf '%s\n' "$_lt_tag"
}
