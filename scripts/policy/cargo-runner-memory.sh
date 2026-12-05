#!/bin/sh
# platform: host-agnostic
# spec: tests/cargo-runner-memory-test.sh -- verify the documented Linux runner memory recipe after an observed OOM.
#       usage: cargo-runner-memory.sh clear|unknown | oom SWAP_FILE BUILD_ROOT
#       Pass the job's observed outcome and the same build root used by the build.
#       This operation reads the active swap inventory and build directory.
#       CARGO_ENV_HOST, CARGO_ENV_MOUNT_ROOT and CARGO_ENV_PROC_SWAPS are fixture overrides.
set -eu

report() { printf '%s: %s\n' "$2" "$3"; exit "$1"; }
usage() {
  printf '%s\n' 'usage: cargo-env.sh --runner-memory clear|unknown | oom SWAP_FILE BUILD_ROOT' >&2
  exit 2
}
case "${1-}:$#" in clear:1|unknown:1|oom:3) ;; *) usage ;; esac
[ "${CARGO_ENV_HOST:-$(uname -s)}" = Linux ] || report 0 not-applicable 'runner is outside Linux'
case "$1" in
  clear) report 0 not-applicable 'Linux job has no observed OOM' ;;
  unknown) report 2 blocked 'observe whether this Linux job ran out of memory' ;;
esac

mount="${CARGO_ENV_MOUNT_ROOT:-/mnt}"
inventory="${CARGO_ENV_PROC_SWAPS:-/proc/swaps}"
swap=$2
root=$3
under_mount() {
  case "$1" in
    *[!A-Za-z0-9_./-]*|*//*|*/./*|*/../*|*/.|*/..|*/) return 1 ;;
    "$mount"/*) return 0 ;;
    *) return 1 ;;
  esac
}
under_mount "$swap" && [ "$swap" != "$mount/swapfile" ] ||
  report 1 fail 'choose a dedicated swap file under /mnt'
under_mount "$root" && [ -d "$root" ] && [ -w "$root" ] && [ -x "$root" ] ||
  report 1 fail 'the build root must be a writable directory under /mnt'
mount_real="$(CDPATH='' cd "$mount" && pwd -P)" ||
  report 2 blocked 'cannot resolve the /mnt directory'
root_real="$(CDPATH='' cd "$root" && pwd -P)" ||
  report 2 blocked 'cannot resolve the build root'
case "$root_real" in
  "$mount_real"/*) ;;
  *) report 1 fail 'the build root resolves outside /mnt' ;;
esac

[ -f "$inventory" ] && [ -r "$inventory" ] && [ ! -L "$inventory" ] ||
  report 2 blocked 'cannot read the active swap inventory'
page_bytes="$(getconf PAGESIZE)" || report 2 blocked 'cannot read the swap header page size'
case "$page_bytes" in ''|*[!0-9]*) report 2 blocked 'invalid swap header page size' ;; esac
[ "$page_bytes" -ge 1024 ] && [ "$page_bytes" -le 1048576 ] ||
  report 2 blocked 'invalid swap header page size'
# spec: tests/cargo-runner-memory-test.sh -- Linux leaves the first page for the swap header.
minimum_kib=$((8388608 - page_bytes / 1024))
result=0
LC_ALL=C awk -v swap="$swap" -v minimum="$minimum_kib" '
  NR == 1 {
    if (NF!=5 || $1!="Filename" || $2!="Type" || $3!="Size" || $4!="Used" || $5!="Priority") corrupt=1
    next
  }
  NF!=5 || $2!~/^(file|partition)$/ || $3!~/^[0-9]+$/ || $4!~/^[0-9]+$/ || $5!~/^-?[0-9]+$/ || $4+0>$3+0 {corrupt=1;next}
  $1==swap {count++; if ($2=="file" && $3+0>=minimum) ready=1}
  END {
    if (NR<1 || corrupt || count>1) exit 2
    if (!ready) exit 1
  }
' "$inventory" || result=$?
case "$result" in
  0) report 0 pass 'Linux runner has dedicated active swap and a writable /mnt build root' ;;
  1) report 1 fail 'the dedicated file needs 8 GiB of active swap' ;;
  *) report 2 blocked 'the active swap inventory is malformed or unreadable' ;;
esac
