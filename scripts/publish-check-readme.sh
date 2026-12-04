#!/bin/sh
# platform: host-agnostic
# spec: tests/publish-first-readme-test.sh -- a complete authenticated release observation is required to exempt the target README.
set -eu
[ "$#" = 3 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
repo=$1
checkout=$2
revision=$3
if ! count=$(gh api "repos/$repo/releases?per_page=1" --jq   'if type == "array" and all(.[]; type == "object" and (.id | type) == "number" and .id > 0) then length else error("invalid release list") end');then
  echo "publish-check-readme: could not read release history for $repo" >&2
  exit 2
fi
case "$count" in
  1) printf '%s has a release already\n' "$repo"; exit 0 ;;
  0) ;;
  *) echo "publish-check-readme: invalid release count for $repo" >&2; exit 2 ;;
esac
# spec: tests/publish-first-readme-test.sh -- use immutable Git bytes and refuse links or a mismatched checkout.
case "$revision" in ''|-*)exit 2;;esac
read_git() { GIT_NO_REPLACE_OBJECTS=1 sh "$SELF/policy/git-read.sh" "$checkout" "$@"; }
head=$(read_git rev-parse --verify HEAD) || exit 2
target=$(read_git rev-parse --verify "$revision^{commit}") || exit 2
[ "$head" = "$target" ] || { echo 'publish-check-readme: checkout differs from release target' >&2; exit 2; }
entry=$(read_git ls-tree "$target" -- README.md) || exit 2
case "$entry" in
  '100644 blob '*|'100755 blob '*) ;;
  *) echo 'publish-check-readme: first-release README is missing or is not a regular file' >&2; exit 1 ;;
esac
w=$(mktemp -d "${TMPDIR:-/tmp}/publish-check-readme.XXXXXX") || exit 2
trap 'rm -rf "$w"' EXIT
read_git show "$target:README.md" > "$w/README.md" || exit 2
sh "$SELF/check-readme-reviewed.sh" "$w/README.md" || exit "$?"
