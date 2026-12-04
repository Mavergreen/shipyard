#!/bin/sh
# platform: host-agnostic
#   usage: move-major-tag.sh RELEASE_TAG
# spec: tests/move-major-tag-test.sh -- advance the moving tag after publication with ancestry and an exact observed-ref lease.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;GIT_TERMINAL_PROMPT=0
export LC_ALL GIT_NO_REPLACE_OBJECTS GIT_TERMINAL_PROMPT
die() { printf 'move-major-tag: %s\n' "$2" >&2;exit "$1"; }
[ "$#" = 1 ] || die 2 'provide the immutable published release tag'
release=$1
case "$release" in *[!v0-9.]*)die 2 'the published release tag must be a vX.Y.Z version';;esac
printf '%s\n' "$release" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+$' ||
 die 2 'the published release tag must be a vX.Y.Z version'
major=${release%%.*}
release_ref=refs/tags/$release
major_ref=refs/tags/$major
shallow=$(git rev-parse --is-shallow-repository) || exit 2
[ "$shallow" = false ] || die 2 'the publisher needs full history to verify ancestry'
target=$(git rev-parse --verify 'HEAD^{commit}') || exit 2
tagger=$(git var GIT_COMMITTER_IDENT) || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/move-major-tag.XXXXXX")
namespace=refs/shipyard/move-major/$(basename "$w")
release_candidate=$namespace/release
major_candidate=$namespace/previous
trap 'rc=$?;git update-ref -d "$release_candidate" >/dev/null 2>&1 || :;git update-ref -d "$major_candidate" >/dev/null 2>&1 || :;rm -rf "$w";exit "$rc"' EXIT

authenticated_git() {
 git -c credential.https://github.com.helper= \
  -c 'credential.https://github.com.helper=!gh auth git-credential' "$@"
}
observe_tags() {
 authenticated_git ls-remote --refs origin "$release_ref" "$major_ref" > "$w/remote" || return 2
 awk -v release="$release_ref" -v major="$major_ref" -v expected_length="${#target}" '
  NF!=2 || $1!~/^[a-f0-9]+$/ || length($1)!=expected_length ||
  ($2!=release && $2!=major) || seen[$2]++ {bad=1}
  END{exit bad?2:0}
 ' "$w/remote" || return 2
 release_object=$(awk -v ref="$release_ref" '$2==ref {print $1}' "$w/remote") || return 2
 previous=$(awk -v ref="$major_ref" '$2==ref {print $1}' "$w/remote") || return 2
}
attempt=0
while [ "$attempt" -lt 3 ];do
 attempt=$((attempt+1))
 observe_tags || die 2 'could not read the complete current remote tag state'
 [ -n "$release_object" ] || die 2 "published tag $release is unavailable"
 set -- "+$release_ref:$release_candidate"
 if [ -n "$previous" ];then set -- "$@" "+$major_ref:$major_candidate";fi
 authenticated_git fetch --quiet --no-tags --no-write-fetch-head origin "$@" ||
  die 2 'could not fetch the observed tag objects'
 actual_release=$(git rev-parse --verify "$release_candidate") || exit 2
 [ "$actual_release" = "$release_object" ] || continue
 released_commit=$(git rev-parse --verify "$release_candidate^{commit}") || exit 2
 [ "$released_commit" = "$target" ] || die 1 "$release points at a different commit"
 if [ -n "$previous" ];then
  actual_major=$(git rev-parse --verify "$major_candidate") || exit 2
  [ "$actual_major" = "$previous" ] || continue
  previous_commit=$(git rev-parse --verify "$major_candidate^{commit}") || exit 2
  ancestry=0;git merge-base --is-ancestor "$target" "$previous_commit" || ancestry=$?
  case "$ancestry" in
   0)printf '%s is already at or ahead of %s\n' "$major" "$release";exit 0;;
   1);;
   *)die 2 'could not determine the current tag ancestry';;
  esac
  ancestry=0;git merge-base --is-ancestor "$previous_commit" "$target" || ancestry=$?
  case "$ancestry" in
   0);;
   1)die 1 "$major is on divergent history";;
   *)die 2 'could not verify advancing ancestry';;
  esac
 fi
 next=$(printf 'object %s\ntype commit\ntag %s\ntagger %s\n\n%s -> %s\n' \
  "$target" "$major" "$tagger" "$major" "$release" | git mktag) || exit 2
 if authenticated_git push "--force-with-lease=$major_ref:$previous" origin "$next:$major_ref" > "$w/push" 2>&1;then
  printf 'moved %s to %s (%s)\n' "$major" "$release" "$target"
  exit 0
 fi
 lease=$previous
 observe_tags || die 2 'could not re-read the tag after the rejected push'
 if [ "$previous" = "$lease" ];then
  cat "$w/push" >&2
  die 2 'the tag write failed while its lease still matched'
 fi
done
die 2 'the tag changed during all advancement attempts'
