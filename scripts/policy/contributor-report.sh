#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-contributor-report-test.sh -- verify a supplied Fleet role receipt using the same native JSON reader as other remote reports.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 13 ] && [ "$2:$4:$6:$8:${10}:${12}" = --repo:--thread:--actor:--actor-id:--expected-role:--readback-sha256 ] || exit 2
policy_sha=$1;thread=$5;actor=$7;actor_id=$9;expect=${11};expected_sha=${13}
repo=$(printf '%s\n' "$3" | awk -v github_repository_query=name -f "$SELF/github-repository.awk") || exit 2
case "$thread" in issue:*|pull:*);;*)exit 2;;esac
kind=${thread%%:*};number=${thread#*:}
case "$number" in ''|0*|*[!0-9]*)exit 2;;esac
case "$actor_id" in ''|0*|*[!0-9]*)exit 2;;esac
case "$actor" in ''|-*|*-|*[!A-Za-z0-9-]*)exit 2;;esac
[ "${#actor}" -le 39 ] || exit 2
case "$expect" in write|maintain|admin);;*)exit 2;;esac
case "$expected_sha" in *[!0-9a-f]*)exit 2;;esac
[ "${#expected_sha}" = 64 ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/contributor-report.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat > "$w/input"
hash=$(shasum -a 256 < "$w/input");input_sha=${hash%% *}
if [ "$input_sha" != "$expected_sha" ] ||
   ! sh "$SELF/structured/read.sh" read-json "$w/input" --out "$w/model" ||
   ! awk -f "$SELF/structured/validate.awk" "$w/model" ||
   ! sh "$SELF/structured/bind-source.sh" "$w/model" "$w/input" json;then
 : > "$w/model"
fi
status=0
awk -v repo="$repo" -v kind="$kind" -v number="$number" -v actor="$actor" \
 -v actor_id="$actor_id" -v expect="$expect" -v input_sha="$input_sha" \
 -v policy_sha="$policy_sha" -f "$SELF/contributor-report.awk" "$w/model" > "$w/report" || status=$?
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report" || exit 2
exit "$status"
