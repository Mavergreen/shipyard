#!/bin/sh
# platform: host-agnostic
#   usage: publish-already-done.sh VERSION SHA OWNER/NAME
#          env in: GH_TOKEN; GITHUB_RUN_ID and GITHUB_WORKFLOW_REF name this run and its workflow
#          Prints already=yes when tag VERSION peels to SHA and a published (not draft) release carries
#          it: another run for SHA won the race and the release this run would cut exists. Prints
#          already=no otherwise -- no tag, a tag on another commit, a tag with no release or a draft, or
#          a lookup that failed -- and the publish's own checks decide as before. Exit 2 is a usage error.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A release is a declared state, not an event"
set -eu
[ "$#" -eq 3 ] || { echo "usage: publish-already-done.sh VERSION SHA OWNER/NAME" >&2; exit 2; }
VER="$1"; SHA="$2"; REPO="$3"
refs="$(git ls-remote "https://github.com/$REPO" "refs/tags/$VER" "refs/tags/$VER^{}" 2>/dev/null)" || {
  echo "::warning::could not list $REPO's tags, so whether another run already published $VER is unchecked" >&2
  echo already=no; exit 0
}
tag="$(printf '%s\n' "$refs" | awk '$2 ~ /\^\{\}$/ { print $1 }')"
[ -n "$tag" ] || tag="$(printf '%s\n' "$refs" | awk 'NR == 1 { print $1 }')"
[ -n "$tag" ] && [ "$tag" = "$SHA" ] || { echo already=no; exit 0; }
draft="$(gh api "repos/$REPO/releases/tags/$VER" --jq '.draft' 2>/dev/null)" || draft=missing
[ "$draft" = false ] || { echo already=no; exit 0; }
self="${GITHUB_RUN_ID:-}"
wf="${GITHUB_WORKFLOW_REF:-}"; wf="${wf%@*}"; wf="${wf#"$REPO"/}"
others="$(gh api "repos/$REPO/actions/runs?head_sha=$SHA&per_page=50" \
  --jq ".workflow_runs[] | select(.id != ${self:-0} and (\"$wf\" == \"\" or .path == \"$wf\")) | .html_url" 2>/dev/null \
  | tr '\n' ' ')" || others=""
others="${others% }"
echo "::notice::$VER is already published from $SHA, by ${others:-another run for this commit}; this run ${self:+(https://github.com/$REPO/actions/runs/$self) }publishes nothing" >&2
echo already=yes
