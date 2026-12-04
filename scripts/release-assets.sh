#!/bin/sh
# platform: host-agnostic
#   usage: release-assets.sh [--notes-only] <dir> [notes-name]
#          Prints the release assets in a downloaded artifact directory, one per line: everything
#          except the notes file and any pre-existing SHA256SUMS (the publish workflow regenerates
#          that). Refuses, exit 1, a missing directory, a missing or empty notes file, notes carrying
#          stand-in-feeds.sh's stand-in heading, an asset named appcast*.xml (a retired feed name), an
#          asset carrying stand-in-feeds.sh's unsigned signature, and a directory with no assets.
#          --notes-only is a release of notes alone, for a product with nothing to attach (a GitHub
#          Action, which its consumers fetch by tag): every notes check stands, it prints nothing,
#          and any asset in the directory is refused rather than silently left behind.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Publishing a
#       release" -- an empty Release body is not a degraded release, it is the defect this refuses to
#       publish: tailscale shipped one on every release, swift-runtime set no body at all.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/stand-in-marker.sh"
notes_only=0
if [ "${1:-}" = --notes-only ]; then notes_only=1; shift; fi
dir="${1:?release-assets: directory required}"
notes="${2:-RELEASE_NOTES.md}"

refuse() { printf 'release-assets: %s\n' "$*" >&2;exit 1; }
# spec: .github/workflows/publish-release.yml -- the notes path is local.
#       The upload path and checksum also have to survive GitHub's filename
#       normalization and the action's comma-separated globs.
safe_name() {
  case "$1" in
    ''|.|..|*'/'*|*'\'*|*'*'*|*'?'*|*'['*|*']'*|*'{'*|*'}'*|*'('*|*')'*|[[:space:]]*|*[[:space:]]) return 1 ;;
  esac
  printf '%s\n' "$1" | LC_ALL=C awk 'NR!=1 || /[\001-\037\177]/ {bad=1} END {exit bad}'
}
safe_name "$notes" && [ "$notes" != SHA256SUMS ] || refuse "unsafe notes filename: $notes"
[ ! -L "$dir" ] && [ ! -L "$dir/$notes" ] || refuse 'the artifact directory and notes must be regular sources'

[ -d "$dir" ] || { echo "release-assets: no such directory: $dir" >&2; exit 1; }
[ -f "$dir/$notes" ] || { echo "release-assets: $notes missing from $dir -- the release would have an empty body" >&2; exit 1; }
[ -s "$dir/$notes" ] || { echo "release-assets: $notes is empty -- the release would have an empty body" >&2; exit 1; }
if grep -qF "$STAND_IN_NOTES_HEADING" "$dir/$notes";then
  refuse "$notes carries stand-in-feeds.sh's stand-in heading -- this dist was never really released"
else
  [ "$?" = 1 ] || refuse "cannot verify $notes"
fi

files=
for f in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
  [ -e "$f" ] || [ -L "$f" ] || continue
  b="${f##*/}"
  [ -f "$f" ] && [ ! -L "$f" ] && [ -r "$f" ] || refuse "unsupported artifact entry: $b"
  case "$b" in
    "$notes"|SHA256SUMS) continue ;;
    appcast*.xml) refuse "$b is a retired feed name -- a product's feed is <short name>.xml (sign_and_appcast.sh --product), the file its updater polls" ;;
  esac
  [ "$notes_only" -eq 0 ] || refuse "--notes-only, but $dir holds $b -- a notes-only release attaches nothing"
  case "$b" in
    *[!A-Za-z0-9._-]*|.*|*.) refuse "asset filename cannot be preserved by GitHub: $b" ;;
  esac
  if grep -qF "edSignature=\"$STAND_IN_SIGNATURE\"" "$f"; then
    refuse "$b carries stand-in-feeds.sh's unsigned signature -- this dist was never really signed"
  else
    [ "$?" = 1 ] || refuse "cannot verify $b"
  fi
  files="${files:+$files
}$f"
done
[ "$notes_only" -eq 1 ] && exit 0
[ -n "$files" ] || refuse "no assets in $dir (only $notes) -- nothing to publish"
printf '%s\n' "$files"
