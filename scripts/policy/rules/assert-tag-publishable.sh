#!/bin/sh
# platform: host-agnostic
#   usage: assert_tag_publishable.sh VERSION REPO_URL
#          Exit 0 to publish, 1 to refuse: any existing tag refuses. The caller's own remote is asked
#          BY URL: publish-release.yml checks out shipyard, never the calling repo, so there is no
#          `origin` here to ask. Every family repo is public, so this needs no token.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "An existing tag refuses the publish"
set -eu
[ "$#" -eq 2 ] || { echo "usage: assert_tag_publishable.sh VERSION REPO_URL" >&2; exit 2; }
VER="$1"; URL="$2"

if [ -z "$VER" ] || ! git check-ref-format "refs/tags/$VER"; then
  echo "assert_tag_publishable: invalid tag name $VER" >&2
  exit 2
fi

# spec: tests/assert_tag_publishable.bats -- Git distinguishes a confirmed empty exact search from an unavailable repository.
rc=0
refs="$(GIT_TERMINAL_PROMPT=0 git ls-remote --exit-code --tags -- "$URL" "refs/tags/$VER" "refs/tags/$VER^{}" 2>/dev/null)" || rc=$?
case "$rc" in
  2) if [ -z "$refs" ]; then echo "tag $VER is free";exit 0;fi ;;
  0) if [ -n "$refs" ]; then
       echo "::error::tag $VER already exists." >&2
       echo "::error::Nothing was published. Re-dispatch this release to compute and build the next version." >&2
       exit 1
     fi ;;
esac
echo "::error::could not read tags from $URL (git ls-remote exit $rc) -- refusing to publish without knowing whether $VER is taken." >&2
exit 1
