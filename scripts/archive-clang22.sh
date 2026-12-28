#!/bin/sh
# platform: host-agnostic
#   usage: archive-clang22.sh PIN_DIR OUT.tar.gz
#          Private offline snapshot only. Includes the configured SDK. Never publish this archive.
# spec: tests/clang22-siblings-test.sh -- exercise a relocated group without the cache
set -eu
[ "$#" = 2 ] && [ -f "$1/siblings" ] || { echo 'usage: archive-clang22.sh PIN_DIR_WITH_SIBLINGS OUT.tar.gz' >&2; exit 2; }
S="$(cd "$(dirname "$0")" && pwd)"
die() { echo "archive-clang22: $*" >&2; exit 1; }
. "$S/lib/clang22-siblings.sh"
out=$2
[ ! -e "$out" ] && [ ! -L "$out" ] || die "$out already exists"
source_prefix="$(sh "$S/fetch_clang22.sh" "$1")"
group="${source_prefix%/*}"
product="${source_prefix##*/}"
case "$product" in clang22|clang22-cross) : ;; *) die "unexpected prefix $source_prefix" ;; esac
host=mac
if [ -d "$group/llvm22/x86_64-unknown-linux-gnu" ]; then host=linux; fi
work="$(mktemp -d "$(dirname "$out")/.archive-clang22.XXXXXX")"
trap 'rm -rf "$work"' EXIT
tree="$work/toolchain"
mkdir "$tree"
for name in "$product" llvm22 libcxx22; do
  cp -pR "$group/$name" "$tree/"
  rm -f "$tree/$name/.mavergreen-archive-sha256" "$tree/$name/.mavergreen-tree-verified"
done
# spec: tests/clang22-siblings-test.sh -- Materialize SDK roots only. Preserve their internal framework links and the pkg's SDKs link.
if [ -L "$tree/$product/SDKs" ]; then mkdir -p "$tree/sdk10-9/SDKs"; fi
for sdk in "$source_prefix"/SDKs/*.sdk; do
  [ -d "$sdk" ] || continue
  dest="$tree/$product/SDKs/${sdk##*/}"
  if [ -L "$dest" ]; then unlink "$dest"; fi
  if [ ! -d "$dest" ]; then
    mkdir "$dest"
    cp -pR "$sdk/." "$dest/"
    # spec: tests/clang22-siblings-test.sh -- Older caches can contain an SDK link back to the SDK itself. Leave the cache intact.
    nested="$dest/${sdk##*/}"
    if [ -L "$nested" ] && [ "$nested" -ef "$sdk" ]; then unlink "$nested"; fi
  fi
done
sh "$S/product-tar.sh" --check-tree "$tree"
split_probe
COPYFILE_DISABLE=1 tar -czf "$work/snapshot" -C "$work" toolchain
ln "$work/snapshot" "$out" || die "cannot create $out"
