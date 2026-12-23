#!/bin/sh
# platform: host-agnostic
#   usage: prune-shipped-notes.sh [--dry-run] [DIR]
#          git rm's every release-notes entry the newest tag HEAD reaches already shipped, and prints
#          each path it removes, one per line; it commits nothing. An entry is shipped when it is
#          tracked, sits under a release-notes .../next/ directory, and is in that tag's tree: the
#          test fleet's notes-shipped uses. --dry-run prints the paths and removes nothing. DIR is the
#          repo, default the current directory. A repo with no tag has shipped nothing.
#          Exit 0 done (also when nothing is shipped), 1 not a git work tree, 2 usage.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release notes" (QUEUE 361) -- deleting a shipped entry ships nothing; fleet's notes-shipped asks for this prune,
#       and tests/prune-shipped-notes-test.sh holds this list equal to that finding's.
set -eu
usage() { echo "usage: prune-shipped-notes.sh [--dry-run] [DIR]" >&2; exit 2; }
dry=no; dir=.
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry=yes ;;
    -*) usage ;;
    *) dir="$1" ;;
  esac
  shift
done
git -C "$dir" rev-parse --is-inside-work-tree > /dev/null 2>&1 \
  || { echo "prune-shipped-notes: $dir is not a git work tree" >&2; exit 1; }
cd "$dir"
cd "$(git rev-parse --show-toplevel)"
tag="$(git describe --tags --abbrev=0 HEAD 2>/dev/null)" || exit 0
list="$(git ls-files -- release-notes | awk '
  { i = index($0, "/next/"); if (i) print substr($0, 1, i + 4) }' | sort -u | while IFS= read -r n; do
    git ls-tree -r --name-only "refs/tags/$tag" -- "$n/"
  done | while IFS= read -r p; do
    if [ -n "$(git ls-files -- "$p")" ]; then printf '%s\n' "$p"; fi
  done)"
[ -n "$list" ] || exit 0
printf '%s\n' "$list"
[ "$dry" = yes ] && exit 0
printf '%s\n' "$list" | while IFS= read -r p; do git rm -q -- "$p"; done
