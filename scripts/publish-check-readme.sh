#!/bin/sh
# platform: host-agnostic
# spec: tests/publish-first-readme-test.sh -- a complete authenticated release observation is required to exempt the target README.
set -eu
[ "$#" = 2 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
repo=$1
readme=$2
if ! count=$(gh api "repos/$repo/releases?per_page=1" --jq   'if type == "array" and all(.[]; type == "object" and (.id | type) == "number" and .id > 0) then length else error("invalid release list") end');then
  echo "publish-check-readme: could not read release history for $repo" >&2
  exit 2
fi
case "$count" in
  1) printf '%s has a release already\n' "$repo"; exit 0 ;;
  0) ;;
  *) echo "publish-check-readme: invalid release count for $repo" >&2; exit 2 ;;
esac
if [ -L "$readme" ];then
  echo "publish-check-readme: first-release README must be a regular file: $readme" >&2
  exit 1
fi
exec sh "$SELF/check-readme-reviewed.sh" "$readme"
