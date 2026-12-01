#!/bin/sh
# platform: host-agnostic
#   usage: extract_dmg.sh DMG OUTDIR
#          Extracts a DMG's single automatically resolved APFS or HFS filesystem with the official
#          pinned Linux x86_64 7zz from fetch_7zz.sh. OUTDIR is the filesystem root, preserving contained
#          pkg bytes; archives inside the filesystem are not expanded. No mounting, root privileges,
#          or execution of image contents. stdout is empty; diagnostics go to stderr.
#          Refuses an unresolved partition table, multiple APFS volumes, unsupported filesystem,
#          warnings, and a populated, non-directory or symlink destination (including trailing /).
#          OUTDIR may be absent or an empty directory; extraction failures leave it as it was.
#          Extraction happens in a private sibling temporary directory, published only after 7zz
#          succeeds. Parent directories are created as needed. Exit 1 on failure, 2 on usage error.
set -eu
[ $# -eq 2 ] && [ -n "$1" ] && [ -n "$2" ] || { echo 'usage: extract_dmg.sh DMG OUTDIR' >&2; exit 2; }
SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
die() { echo "extract_dmg: $*" >&2; exit 1; }
[ -f "$1" ] || die "not a regular image: $1"
image="$(CDPATH= cd -- "$(dirname -- "$1")" && pwd -P)/$(basename -- "$1")"
out=$2
while [ "${out%/}" != "$out" ]; do out=${out%/}; done
case "$out" in ''|.|..) die "invalid destination: $2" ;; esac
case "$(basename -- "$out")" in .|..) die "invalid destination: $2" ;; esac
available() {
  [ ! -L "$out" ] && { [ ! -e "$out" ] || { [ -d "$out" ] && [ -z "$(ls -A "$out")" ]; }; }
}
available || die "destination must be absent or an empty directory, never a symlink: $2"
mkdir -p "$(dirname -- "$out")"
out="$(CDPATH= cd -- "$(dirname -- "$out")" && pwd -P)/$(basename -- "$out")"
sevenzip=$(sh "$SELF/fetch_7zz.sh") || die 'cannot fetch verified 7zz'
tmp=$(mktemp -d "$(dirname -- "$out")/.extract-dmg.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
"$sevenzip" l -slt -sccUTF-8 -- "$image" > "$tmp/list" < /dev/null || { cat "$tmp/list" >&2; die "cannot read $image"; }
# platform: 7zz auto-opens the unique DMG main partition. With multiple candidates it lists partition
#           files instead; APFS's multi-volume comment adds "Volume: N" (ip7z/7zip 26.06 handlers).
#           Inspect only archive properties, before ----------, so file names cannot change the verdict.
filesystem=$(awk '
  /^----------$/ { exit }
  /^Type = / { if (++n == 1) first = substr($0, 8); last = substr($0, 8) }
  /^Volume: / { multi = 1 }
  /^(Warnings|Warning|Errors|Error) = / { bad = 1 }
  END { if (first == "Dmg" && (last == "APFS" || last == "HFS") && !multi && !bad) print last; else exit 1 }
' "$tmp/list") || { cat "$tmp/list" >&2; die 'image must resolve to one APFS or HFS filesystem without warnings (no ambiguous partitions or volumes)'; }
"$sevenzip" x -y -sccUTF-8 "-o$tmp/tree" -- "$image" >&2 < /dev/null || die "extraction failed: $image"
[ -d "$tmp/tree" ] || die '7zz produced no filesystem tree'
tree="$tmp/tree"
# platform: 7zz's HFS handler includes the volume name as a top-level directory; APFS exposes its
#           root directly. Strip exactly one HFS directory, refusing an unexpected reader layout.
if [ "$filesystem" = HFS ]; then
  n=0
  for entry in "$tree"/* "$tree"/.[!.]* "$tree"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    n=$((n + 1)); volume=$entry
  done
  [ "$n" = 1 ] && [ -d "$volume" ] && [ ! -L "$volume" ] || die 'HFS reader did not produce a single volume directory'
  tree=$volume
fi
available || die "destination changed during extraction: $out"
if [ -d "$out" ]; then rmdir "$out" || die "cannot remove empty destination: $out"; fi
mv "$tree" "$out" || die "cannot publish filesystem tree: $out"
