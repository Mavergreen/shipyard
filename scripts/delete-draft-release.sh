#!/bin/sh
# platform: host-agnostic
#   usage: delete-draft-release.sh OWNER/REPO TAG     (needs gh, authenticated via GH_TOKEN)
#          Deletes every DRAFT release of one tag -- never a published one. publish-release.yml calls
#          it between publish attempts and after the last one fails, so a failed publish leaves
#          nothing behind. The tag is matched exactly, and only releases GitHub reports as draft are
#          touched: published releases, and drafts of any other tag, are never deleted. A listing
#          that fails exits non-zero rather than reporting "no drafts" -- a cleanup that cannot look
#          must not say it looked.
# platform: a draft is left at all because action-gh-release creates the release as a draft,
#           uploads the assets, and only then publishes it, which is when the tag is minted -- a
#           failed upload stops it in between. golang's 1.26.8-mavericks.3 lost its native .pkg to
#           "other side closed" and sat as a draft with no tag, invisible to Renovate, to the
#           appcast, to every sibling, with its ingredient bump unshipped.
set -eu
repo="${1:?usage: delete-draft-release.sh OWNER/REPO TAG}"
tag="${2:?usage: delete-draft-release.sh OWNER/REPO TAG}"

# platform: listed on its own line, not in the pipe below: a pipeline's status is its LAST
#           command's, so a failing gh would read as an empty list. --paginate prints one JSON array
#           per page, back to back.
pages="$(gh api "repos/$repo/releases?per_page=100" --paginate)"
ids="$(printf '%s\n' "$pages" | python3 -c '
import json, sys

def unique_object(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError("duplicate release metadata key")
        obj[key] = value
    return obj

tag = sys.argv[1]
text = sys.stdin.read()
decoder = json.JSONDecoder(object_pairs_hook=unique_object)
i = 0
seen_ids = set()
matches = []
seen_page = False
try:
    while True:
        while i < len(text) and text[i].isspace():
            i += 1
        if i == len(text):
            break
        page, i = decoder.raw_decode(text, i)
        if not isinstance(page, list):
            raise ValueError("release page must be an array")
        seen_page = True
        for release in page:
            if not isinstance(release, dict):
                raise ValueError("malformed release record")
            release_id = release.get("id")
            draft = release.get("draft")
            release_tag = release.get("tag_name")
            if type(release_id) is not int or release_id < 1 or release_id in seen_ids:
                raise ValueError("invalid or duplicate release ID")
            if type(draft) is not bool or not isinstance(release_tag, str) or not release_tag:
                raise ValueError("unsupported release tag or draft state")
            seen_ids.add(release_id)
            if draft and release_tag == tag:
                matches.append(release_id)
    if not seen_page:
        raise ValueError("missing release page")
except ValueError as error:
    sys.exit("delete-draft-release: cannot verify listing: " + str(error))
for release_id in matches:
    print(release_id)
' "$tag")"

if [ -z "$ids" ]; then
  echo "delete-draft-release: no draft release of $tag in $repo"
  exit 0
fi
for id in $ids; do
  gh api -X DELETE "repos/$repo/releases/$id" >/dev/null
  echo "delete-draft-release: deleted draft release $id ($tag) in $repo"
done
