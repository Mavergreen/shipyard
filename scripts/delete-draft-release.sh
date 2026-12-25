#!/bin/sh
# platform: host-agnostic
#   usage: delete-draft-release.sh [--run RUN_ID] OWNER/REPO TAG     (needs gh, authenticated via GH_TOKEN)
#          Deletes every DRAFT release of one tag -- never a published one. publish-release.yml calls
#          it between publish attempts and after the last one fails, so a failed publish leaves
#          nothing behind. The tag is matched exactly, and only releases GitHub reports as draft are
#          touched: published releases, and drafts of any other tag, are never deleted. A listing
#          that fails exits non-zero rather than reporting "no drafts" -- a cleanup that cannot look
#          must not say it looked.
#          --run RUN_ID: only the drafts whose body carries "<!-- Mavergreen-Publish-Run: RUN_ID -->", the
#          marker publish-own-release.sh writes, so a run deletes its own draft and never another run's
#          in-flight draft of the same tag (QUEUE 387).
# platform: a draft is left at all because publish-own-release.sh creates the release as a draft,
#           uploads the assets, and only then publishes it, which is when the tag is minted -- a
#           failed upload stops it in between. golang's 1.26.8-mavericks.3 lost its native .pkg to
#           "other side closed" and sat as a draft with no tag, invisible to Renovate, to the
#           appcast, to every sibling, with its ingredient bump unshipped.
set -eu
run=""
if [ "${1:-}" = --run ]; then
  [ "$#" -eq 4 ] || { echo "usage: delete-draft-release.sh [--run RUN_ID] OWNER/REPO TAG" >&2; exit 2; }
  run="$2"; shift 2
  [ -n "$run" ] || { echo "delete-draft-release: --run needs a run id; an empty one would match every draft" >&2; exit 2; }
fi
repo="${1:?usage: delete-draft-release.sh [--run RUN_ID] OWNER/REPO TAG}"
tag="${2:?usage: delete-draft-release.sh [--run RUN_ID] OWNER/REPO TAG}"

# platform: listed on its own line, not in the pipe below: a pipeline's status is its LAST
#           command's, so a failing gh would read as an empty list. --paginate prints one JSON array
#           per page, back to back.
pages="$(gh api "repos/$repo/releases?per_page=100" --paginate)"
ids="$(printf '%s\n' "$pages" | python3 -c '
import json, sys
tag, run, text, dec, i = sys.argv[1], sys.argv[2], sys.stdin.read(), json.JSONDecoder(), 0
mark = "<!-- Mavergreen-Publish-Run: %s -->" % run
while True:
    while i < len(text) and text[i].isspace():
        i += 1
    if i >= len(text):
        break
    page, i = dec.raw_decode(text, i)
    for r in page:
        if r.get("draft") is True and r.get("tag_name") == tag and (not run or mark in (r.get("body") or "").splitlines()):
            print(r["id"])
' "$tag" "$run")"

if [ -z "$ids" ]; then
  echo "delete-draft-release: no draft release of $tag${run:+ by run $run} in $repo"
  exit 0
fi
for id in $ids; do
  gh api -X DELETE "repos/$repo/releases/$id" >/dev/null
  echo "delete-draft-release: deleted draft release $id ($tag) in $repo"
done
