#!/bin/sh
# platform: host-agnostic
#   usage: apply_patches.sh SRC PATCHDIR
#          Applies every PATCHDIR/*.patch to SRC in name order, once. SRC/.mavergreen-patches records
#          the SHA-256 of each patch applied: a second run with the same set does nothing, and one
#          with a different set is refused (SRC must be unpacked afresh). Exit 1 names the patch that
#          does not apply.
set -eu
[ "$#" -eq 2 ] || { echo "usage: apply_patches.sh SRC PATCHDIR" >&2; exit 2; }
src="$(cd "$1" && pwd)" && dir="$(cd "$2" && pwd)" || { echo "apply_patches.sh: cannot read $1 or $2" >&2; exit 1; }

[ -r "$dir" ] || { echo "apply_patches.sh: cannot read $dir" >&2; exit 1; }
LC_ALL=C; export LC_ALL
w=$(mktemp -d "${TMPDIR:-/tmp}/apply-patches.XXXXXX") || exit 1
trap 'rm -rf "$w"' EXIT
mkdir "$w/patches" || exit 1
: > "$w/receipt"
# spec: tests/apply_patches.bats -- freeze and hash the full set before mutating source.
for p in "$dir"/*.patch; do
  [ -f "$p" ] || continue
  base=${p##*/}
  cp "$p" "$w/patches/$base" && (cd "$w/patches" && shasum -a 256 -- "$base") >> "$w/receipt" ||
    { echo "apply_patches.sh: cannot read and hash $p" >&2; exit 1; }
done
want=$(cat "$w/receipt") || exit 1
if [ -f "$src/.mavergreen-patches" ]; then
  [ "$(cat "$src/.mavergreen-patches")" = "$want" ] && { echo "patches already applied to $src"; exit 0; }
  echo "apply_patches.sh: $src was patched with a different set than $dir holds; unpack it afresh" >&2
  exit 1
fi
for p in "$w/patches"/*.patch; do
  [ -f "$p" ] || continue
  echo "applying ${p##*/}"
  (cd "$src" && patch -p1 -E -F 0 -N -t -s -V none < "$p") \
    || { echo "apply_patches.sh: ${p##*/} does not apply cleanly to $src" >&2; exit 1; }
  awk '/^--- /{f=$2} /^\+\+\+ \/dev\/null/{print f}' "$p" | while IFS= read -r f; do
    f="${f#*/}"
    [ -f "$src/$f" ] && [ ! -s "$src/$f" ] && rm -f "$src/$f"
    :
  done
done
printf '%s\n' "$want" > "$src/.mavergreen-patches"
