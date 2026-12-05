#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-notes-readme-test.sh -- generate the shared guide pointer and check the frozen legacy README for a selected release.
set -eu
POLICY=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
pointer() {
 printf '%s\n' '[Release notes conventions](https://github.com/Mavergreen/shipyard/blob/main/claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md#release-notes)'
}
if [ "$#" = 1 ] && [ "$1" = --pointer ];then
 pointer
 exit 0
fi
[ "$#" = 2 ] && [ -d "$1" ] && [ -f "$2" ] && [ ! -L "$2" ] || exit 2
root=$1;snapshot=$2;readme=release-notes/README.md
sh "$POLICY/format.sh" validate "$snapshot" || exit 2
if ! awk -F '\t' -v path="$readme" '$1=="subject" && $2==path {found=1} END{exit !found}' "$snapshot";then
 [ ! -e "$root/$readme" ] && [ ! -L "$root/$readme" ] || exit 2
 exit 3
fi
w=$(mktemp -d "${TMPDIR:-/tmp}/notes-readme.XXXXXX")
trap 'rm -rf "$w"' EXIT
sh "$POLICY/freeze-input.sh" "$root" "$snapshot" "$readme" "$w/readme" || exit 2
pointer > "$w/pointer" || exit 2
cmp -s "$w/readme" "$w/pointer"
