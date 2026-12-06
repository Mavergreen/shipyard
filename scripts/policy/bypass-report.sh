#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-bypass-report-test.sh -- verify the selected ruleset facts from a supplied Fleet receipt.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 19 ] &&
 [ "$2:$4:$6:$8:${10}:${12}:${14}:${16}:${18}" = --repo:--collaborator:--expected-main:--ruleset:--bypass-actor:--expected-role:--expected-mode:--expected-repository-ids:--readback-sha256 ] || exit 2
policy_sha=$1; person=$5; revision=$7; ruleset=$9; actor=${11}; role=${13}; mode=${15}; ids=${17}; expected_sha=${19}
repo=$(printf '%s\n' "$3" | awk -v github_repository_query=name -f "$SELF/github-repository.awk") || exit 2
case "$person" in *:*)person_login=${person%%:*};person_id=${person#*:};;*)exit 2;;esac
case "$person_login" in ''|-*|*-|*[!A-Za-z0-9-]*)exit 2;;esac
[ "${#person_login}" -le 39 ] || exit 2
case "$ruleset" in Repository:*|Organization:*);;*)exit 2;;esac
case "$actor" in User:*|RepositoryRole:*);;*)exit 2;;esac
case "$role" in write|maintain|admin);;*)exit 2;;esac
case "$mode" in always|pull_request);;*)exit 2;;esac
case "$revision$expected_sha" in *[!0123456789abcdef]*)exit 2;;esac
[ "${#revision}" = 40 ] && [ "${#expected_sha}" = 64 ] || exit 2
case "$ids" in ''|*[!0-9,]*)exit 2;;esac
for id in "$person_id" "${ruleset#*:}" "${actor#*:}";do
 case "$id" in ''|0*|*[!0-9]*)exit 2;;esac
done
w=$(mktemp -d "${TMPDIR:-/tmp}/bypass-report.XXXXXX")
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
awk -v repo="$repo" -v person_login="$person_login" -v person_id="$person_id" -v revision="$revision" \
 -v ruleset_type="${ruleset%%:*}" -v ruleset_id="${ruleset#*:}" -v actor_type="${actor%%:*}" -v actor_id="${actor#*:}" \
 -v role="$role" -v mode="$mode" -v expected_ids="$ids" -v input_sha="$input_sha" -v policy_sha="$policy_sha" \
 -f "$SELF/bypass-report.awk" "$w/model" > "$w/report" || status=$?
sh "$SELF/format.sh" validate "$w/report" || exit 2
cat "$w/report" || exit 2
exit "$status"
