#!/bin/sh
# platform: host-agnostic
# usage: maintainer-release-summary.sh ROOT RELEASE_TAG RELEASE_COMMIT
# spec: tests/policy-maintainer-workflow-test.sh -- report the exact host obligation after a published Shipyard release.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$SELF/../lib/vercmp.sh"
[ "$#" = 3 ] || exit 2
root=$(sh "$SELF/repository-root.sh" "$1") || exit 2
tag=$2;release=$3
fail() { printf 'maintainer-release-summary: %s\n' "$1" >&2;exit 2; }
printf '%s\n' "$tag" | awk 'NR==1 && /^v[0-9]+[.][0-9]+[.][0-9]+$/ {ok=1} END{exit NR!=1 || !ok}' ||
 fail 'use an exact published Shipyard release tag'
case "${#release}" in 40|64);;*)fail 'select an immutable release commit';;esac
case "$release" in *[!0-9a-f]*)fail 'select an immutable release commit';;esac
git_read() { sh "$SELF/git-read.sh" "$root" "$@"; }
[ "$(git_read rev-parse --verify "refs/tags/$tag^{commit}")" = "$release" ] || fail 'the release tag differs from the published commit'
w=$(mktemp -d "${TMPDIR:-/tmp}/maintainer-release-summary.XXXXXX")
trap 'rm -rf "$w"' EXIT
git_read version-refs > "$w/refs" || exit 2
awk -F '\t' '$1~/^refs\/tags\/v[0-9]+[.][0-9]+[.][0-9]+$/ {print substr($1,11)}' "$w/refs" > "$w/tags"
previous_tag=;previous=
while IFS= read -r candidate;do
 [ "$(ver_cmp "${candidate#v}" "${tag#v}")" = -1 ] || continue
 if [ -n "$previous_tag" ];then
  [ "$(ver_cmp "${candidate#v}" "${previous_tag#v}")" = 1 ] || continue
 fi
 candidate_commit=$(git_read rev-parse --verify "refs/tags/$candidate^{commit}") || exit 2
 ancestry=0
 git_read ancestor "$candidate_commit" "$release" || ancestry=$?
 case "$ancestry" in
  0)previous_tag=$candidate;previous=$candidate_commit;;
  1);;
  *)fail 'previous release ancestry cannot be established';;
 esac
done < "$w/tags"
[ -n "$previous" ] || fail 'no earlier release is available for the installation comparison'
status=0
sh "$SELF/maintainer-test-plan.sh" --root "$root" --previous "$previous" --release "$release" --out "$w/plan" || status=$?
case "$status" in 0|1);;*)fail 'the maintainer test plan could not be established';;esac
[ "$(git_read rev-parse --verify "refs/tags/$tag^{commit}")" = "$release" ] &&
 [ "$(git_read rev-parse --verify "refs/tags/$previous_tag^{commit}")" = "$previous" ] &&
 git_read version-refs > "$w/current-refs" && cmp -s "$w/refs" "$w/current-refs" ||
 fail 'a release reference changed during planning'
printf '## Shipyard maintainer tests\n\n%s compared with %s.\n\n' "$tag" "$previous_tag"
if [ "$status" = 0 ];then
 printf 'No installed Shipyard paths changed.\n'
else
 printf 'Run the required suites on the published installation.\n\n'
 awk -F '\t' '$1=="result" && $2=="shipyard-maintainer-host-tests" && $3=="blocked" {split($4,part,":");print "- " part[1] " runs `" part[2] "`"}' "$w/plan"
 printf '\nCapture the results with `scripts/policy/maintainer-test-capture.sh` using previous commit `%s`.\n' "$previous"
fi
