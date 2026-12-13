#!/bin/sh
# platform: host-agnostic
#   usage: release-notes-entries.sh --root DIR --notes NR --base TAG|"" --rev REV [--shipped]
#          Prints, one per line and sorted, the entries under NR/next/ (NR is release-notes/ or a
#          product's release-notes/<short>/) that belong to the release at REV: a changes/<slug> added
#          since BASE, and a kind, rebuild or requires/<short> at REV that a commit since BASE touched
#          (added, changed, or removed and added back, so the same kind can be declared twice in a row). With no BASE
#          (a first release) every entry at REV belongs to it. With --shipped, prints instead the entries
#          at REV that do not: what earlier releases shipped and next/ still holds.
#          Exit 1 when a changes/ entry that BASE already holds was edited (it shipped; write a new
#          slug), 2 on a usage error or a BASE or REV git cannot resolve.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Release notes"
# spec: tests/release-notes-entries-test.sh
set -eu
usage() { echo "usage: release-notes-entries.sh --root DIR --notes NR --base TAG|\"\" --rev REV [--shipped]" >&2; exit 2; }
ROOT=""; NR=""; BASE=""; BASE_SET=no; REV=""; SHIPPED=no
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || usage; ROOT="$2"; shift 2 ;;
    --notes) [ $# -ge 2 ] || usage; NR="${2%/}"; shift 2 ;;
    --base) [ $# -ge 2 ] || usage; BASE="$2"; BASE_SET=yes; shift 2 ;;
    --rev) [ $# -ge 2 ] || usage; REV="$2"; shift 2 ;;
    --shipped) SHIPPED=yes; shift ;;
    *) usage ;;
  esac
done
[ -n "$ROOT" ] && [ -n "$NR" ] && [ "$BASE_SET" = yes ] && [ -n "$REV" ] || usage
git -C "$ROOT" rev-parse -q --verify "$REV^{commit}" >/dev/null || { echo "release-notes-entries: $REV is not a commit in $ROOT" >&2; exit 2; }
[ -z "$BASE" ] || git -C "$ROOT" rev-parse -q --verify "refs/tags/$BASE^{commit}" >/dev/null \
  || { echo "release-notes-entries: $BASE is not a tag in $ROOT" >&2; exit 2; }

N="$NR/next/"
at_rev() { git -C "$ROOT" ls-tree -r --name-only "$REV" -- "$N" | sed "s|^$N||" | LC_ALL=C sort; }
if [ -z "$BASE" ]; then
  [ "$SHIPPED" = yes ] || at_rev
  exit 0
fi
TAB="$(printf '\t')"
moved="$(git -C "$ROOT" diff --no-renames --name-status "refs/tags/$BASE" "$REV" -- "$N" | sed "s|$TAB$N|$TAB|")"
edited="$(printf '%s\n' "$moved" | awk -F"$TAB" '$1 == "M" && $2 ~ /^changes\// { print $2 }')"
if [ -n "$edited" ]; then
  for e in $edited; do
    echo "release-notes-entries: $NR/next/$e shipped in an earlier release and was edited since $BASE; leave it as it shipped, and write the new text as a new changes/<slug>" >&2
  done
  exit 1
fi
# spec: SKILL.md "Release notes" -- a kind, rebuild or requires/<short> at REV that a commit since
#       BASE touched belongs to this release even when it reads as it did at BASE: re-declaring the
#       same kind (git rm, then add it back) is how two releases in a row are both patch
mine="$(printf '%s\n' "$moved" | awk -F"$TAB" '$1 == "A" || ($1 == "M" && $2 !~ /^changes\//) { print $2 }'
  at_rev | while IFS= read -r _e; do
    [ "${_e#changes/}" = "$_e" ] || continue
    [ -z "$(git -C "$ROOT" log -1 --format=%H "refs/tags/$BASE..$REV" -- "$N$_e")" ] || printf '%s\n' "$_e"
  done)"
mine="$(printf '%s\n' "$mine" | grep . | LC_ALL=C sort -u || :)"
if [ "$SHIPPED" = no ]; then
  [ -z "$mine" ] || printf '%s\n' "$mine"
else
  at_rev | { if [ -n "$mine" ]; then grep -vxF -e "$mine" || true; else cat; fi; }
fi
