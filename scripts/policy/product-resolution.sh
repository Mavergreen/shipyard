#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-product-resolution-test.sh -- verify the selected physical Recaulk copy using effective Clang driver arguments.
set -eu
LC_ALL=C
export LC_ALL
block() {
  printf 'product-resolution: %s\n' "$*" >&2
  exit 2
}
[ "$#" -eq 3 ] || block 'usage: product-resolution.sh CLANG22_PREFIX COMMAND_DIRECTORY CLANG_DRY_RUN_TRACE'
selected=$(CDPATH='' cd "$1" && pwd -P) || block 'invalid selected prefix'
command_dir=$(CDPATH='' cd "$2" && pwd -P) || block 'invalid compiler command directory'
[ -f "$3" ] || block 'invalid compiler trace'
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/product-resolution.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat < "$3" > "$w/trace" || block 'cannot snapshot compiler trace'
if ! awk -f "$here/product-resolution-trace.awk" "$w/trace" > "$w/paths"; then
  reason=$(awk -F '\t' '$1=="invalid" {print $2; exit}' "$w/paths")
  block "${reason:-could not parse compiler trace}"
fi
header_root() {
  if [ -f "$1/recaulk/_recaulk_macports_string.h" ]; then
    physical=$(CDPATH='' cd "$1/recaulk" && pwd -P) || block "unreadable header directory: $1/recaulk"
  elif [ -f "$1/_recaulk_macports_string.h" ]; then
    physical=$(CDPATH='' cd "$1" && pwd -P) || block "unreadable header directory: $1"
  else
    return 0
  fi
  case "$physical" in
    */include/recaulk) printf '%s\n' "${physical%/include/recaulk}" ;;
    *) printf '%s\n' "$physical" ;;
  esac
}
library_root() {
  path=$1
  hops=0
  while :; do
    parent=$(CDPATH='' cd "${path%/*}" && pwd -P) || block "unreadable library directory: $path"
    path=$parent/${path##*/}
    [ -L "$path" ] || break
    hops=$((hops + 1))
    [ "$hops" -le 40 ] || block "could not resolve Recaulk library: $1"
    target=$(readlink "$path") || block "could not resolve Recaulk library: $path"
    case "$target" in
      /*) path=$target ;;
      *) path=$parent/$target ;;
    esac
  done
  [ -f "$path" ] || block "unreadable Recaulk library: $path"
  case "$parent" in
    */lib) printf '%s\n' "${parent%/lib}" ;;
    *) printf '%s\n' "$parent" ;;
  esac
}
tab=$(printf '\t')
: > "$w/roots"
while IFS=$tab read -r kind path; do
  case "$path" in /*) ;; *) path=$command_dir/$path ;; esac
  case "$kind" in
    header) header_root "$path" >> "$w/roots" ;;
    libdir)
      for lib in "$path"/librecaulk.a "$path"/librecaulk.dylib "$path"/librecaulk.so "$path"/librecaulk-[A-Za-z]*.a; do
        if [ -f "$lib" ] || [ -L "$lib" ]; then library_root "$lib" >> "$w/roots"; fi
      done ;;
    library) library_root "$path" >> "$w/roots" ;;
    *) block 'unknown compiler trace record' ;;
  esac
done < "$w/paths"
sort -u "$w/roots" > "$w/copies"
seen=0
status=0
while IFS= read -r copy; do
  if [ "$copy" = "$selected" ]; then
    seen=1
  else
    printf 'product-resolution: remove the second include or library path: %s\n' "$copy" >&2
    status=1
  fi
done < "$w/copies"
if [ "$seen" -eq 0 ]; then
  if [ -s "$w/copies" ]; then
    printf 'product-resolution: expected selected Recaulk under %s\n' "$selected" >&2
  else
    printf 'product-resolution: no selected Recaulk input is visible\n' >&2
  fi
  exit 1
fi
[ "$status" -eq 0 ] || exit "$status"
trace_hash=$(shasum -a 256 < "$w/trace") || block 'cannot digest compiler trace'
printf 'selected Recaulk: %s\ntrace SHA-256: %s\n' "$selected" "${trace_hash%% *}"
