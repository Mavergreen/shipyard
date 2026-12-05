#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/runner-memory.md -- only an observed Linux OOM triggers the dedicated swap and build root gate.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
E="$here/../scripts/cargo-env.sh"
runner="$here/../scripts/policy/cargo-runner-memory.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/cargo-runner-memory.XXXXXX")"
w="$(CDPATH='' cd "$w" && pwd -P)"
trap 'rm -rf "$w"' EXIT
fail() { printf 'FAIL: cargo runner memory: %s\n' "$*" >&2; cat "$w/out" >&2; exit 1; }
CARGO_ENV_HOST=Linux
CARGO_ENV_MOUNT_ROOT="$w/mnt"
CARGO_ENV_PROC_SWAPS="$w/swaps"
export CARGO_ENV_HOST CARGO_ENV_MOUNT_ROOT CARGO_ENV_PROC_SWAPS
mkdir -p "$w/mnt/build" "$w/outside"
ln -s "$w/outside" "$w/mnt/escape"
swap="$w/mnt/shipyard-swap"
header() { printf 'Filename Type Size Used Priority\n'; }
observe() {
  result=0
  sh "$E" --runner-memory "$@" > "$w/out" 2>&1 || result=$?
}
observe clear
[ "$result" = 0 ] && grep -qx 'not-applicable: Linux job has no observed OOM' "$w/out" || fail 'clear Linux job skips remediation'
observe unknown
[ "$result" = 2 ] && grep -q '^blocked:' "$w/out" || fail 'an unknown Linux job needs an OOM observation'
CARGO_ENV_HOST=Darwin sh "$E" --runner-memory oom "$swap" "$w/mnt/build" > "$w/out" || fail 'Darwin has no Linux runner recipe'
grep -qx 'not-applicable: runner is outside Linux' "$w/out" || fail 'non-Linux status is explicit'

observe oom "$swap" "$w/mnt/build"
[ "$result" = 2 ] && grep -q '^blocked:' "$w/out" || fail 'unavailable swap state must block'

page_kib="$(( $(getconf PAGESIZE) / 1024 ))"
{ header; printf '%s file %s 0 -2\n' "$w/mnt/swapfile" "$((8388608 - page_kib))"; } > "$w/swaps"
observe oom "$swap" "$w/mnt/build"
[ "$result" = 1 ] && grep -q '^fail:.*active swap' "$w/out" || fail 'the image swap cannot stand in for the dedicated file'
observe oom "$w/mnt/swapfile" "$w/mnt/build"
[ "$result" = 1 ] && grep -q '^fail:.*dedicated' "$w/out" || fail 'the default image swap path cannot be selected'

{ header; printf '%s file 4096 0 -2\n' "$swap"; } > "$w/swaps"
observe oom "$swap" "$w/mnt/build"
[ "$result" = 1 ] && grep -q '^fail:.*active swap' "$w/out" || fail 'undersized swap fails'
{ header; printf '%s file %s 12 -4\n' "$swap" "$((8388608 - page_kib))"; } > "$w/swaps"
sh "$runner" oom "$swap" "$w/mnt/build" > "$w/out" || fail 'registered operation verifies the dedicated recipe'
grep -q '^pass:' "$w/out" || fail 'ready observation is explicit'
observe oom "$swap" "$w/mnt/escape"
[ "$result" = 1 ] && grep -q '^fail:.*build root' "$w/out" || fail 'a symlink crossing the mount boundary cannot satisfy the build root'
observe oom "$swap" "$w/mnt"
[ "$result" = 1 ] && grep -q '^fail:.*build root' "$w/out" || fail 'the mount itself is not a dedicated build root'
observe oom "$swap" "$w/mnt/../outside"
[ "$result" = 1 ] && grep -q '^fail:.*build root' "$w/out" || fail 'a traversal cannot satisfy the build root'
{ header; printf '%s file 9000000 0 -4\n' "$swap"; printf '%s\n' 'truncated swap inventory'; } > "$w/swaps"
observe oom "$swap" "$w/mnt/build"
[ "$result" = 2 ] && grep -q '^blocked:' "$w/out" || fail 'a valid row cannot launder corrupt inventory'
printf 'PASS: cargo runner memory\n'
