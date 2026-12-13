#!/bin/sh
# platform: host-agnostic
#   usage: resolve-run-version.sh <major>
#          The shipyard release a job of this run installs from install@v<major>: the newest
#          v<major>.Y.Z published at or before the run's created_at, so every job of a run, and every
#          re-run of it, gets the same one however many releases land meanwhile. Reads
#          GITHUB_REPOSITORY and GITHUB_RUN_ID, asks GitHub through gh, and prints X.Y.Z. Exit 1,
#          saying why on stderr, when it cannot tell; the caller falls back to the ref's release.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Every job in a run
#       installs the same shipyard"
set -eu
major="${1:?resolve-run-version: major required}"
: "${GITHUB_REPOSITORY:?resolve-run-version: GITHUB_REPOSITORY unset}"
: "${GITHUB_RUN_ID:?resolve-run-version: GITHUB_RUN_ID unset}"
created="$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID" --jq .created_at)" \
  || { echo "resolve-run-version: cannot read run $GITHUB_RUN_ID of $GITHUB_REPOSITORY" >&2; exit 1; }
[ -n "$created" ] || { echo "resolve-run-version: run $GITHUB_RUN_ID has no created_at" >&2; exit 1; }
rels="$(gh api 'repos/Mavergreen/shipyard/releases?per_page=100' \
  --jq '.[] | select(.draft | not) | select(.prerelease | not) | "\(.tag_name) \(.published_at)"')" \
  || { echo "resolve-run-version: cannot list shipyard releases" >&2; exit 1; }
ver="$(printf '%s\n' "$rels" | awk -v m="$major" -v c="$created" '
  $2 != "" && $2 <= c && $1 ~ "^v" m "\\.[0-9]+\\.[0-9]+$" {
    split(substr($1, 2), p, ".")
    if (!n || p[2] > b2 || p[2] == b2 && p[3] > b3) { n = 1; b2 = p[2] + 0; b3 = p[3] + 0 }
  }
  END { if (n) printf "%s.%d.%d\n", m, b2, b3 }')"
[ -n "$ver" ] || { echo "resolve-run-version: no v$major shipyard release was published by $created" >&2; exit 1; }
printf '%s\n' "$ver"
