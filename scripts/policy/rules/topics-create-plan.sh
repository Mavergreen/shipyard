#!/bin/sh
# platform: host-agnostic
# spec: tests/repo-topics-test.sh -- validate the complete positional create intent without a GitHub client.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)
[ "$#" -ge 4 ] || exit 2
name=$1; description=$2; kind=$3; shift 3
if ! printf '%s\n' "$name" | LC_ALL=C awk 'NR==1 && /^[A-Za-z0-9_][A-Za-z0-9._-]*$/ {ok=1} END{exit !(NR==1 && ok)}';then
 echo 'setup-family-repo: NAME must be a literal repository name' >&2
 exit 1
fi
if ! printf '%s\n' "$description" | LC_ALL=C awk 'NR==1 && /[^ \t]/ && !/[\001-\037\177]/ {ok=1} END{exit !(NR==1 && ok)}';then
 echo 'setup-family-repo: DESCRIPTION must be nonempty and on one line' >&2
 exit 1
fi
family=$(sh "$SELF/repo-topics.sh" family) || exit 2
kinds=$(sh "$SELF/repo-topics.sh" kinds) || exit 2
selected=no
for allowed in $kinds;do [ "$allowed" != "$kind" ] || selected=yes;done
[ "$selected" = yes ] || {
 printf 'repo-topics: %s: no kind topic in KIND argument %s\n' "$name" "$kind" >&2
 exit 1
}
sh "$SELF/repo-topics.sh" check "$name" $family "$kind" "$@" || exit "$?"
seen=
for topic do
 for reserved in $family $kinds $seen;do
  [ "$topic" != "$reserved" ] || {
   printf 'repo-topics: %s: repeated or reserved subject topic %s\n' "$name" "$topic" >&2
   exit 1
  }
 done
 seen="$seen $topic"
done
printf '%s\n' $family "$kind" "$@"
