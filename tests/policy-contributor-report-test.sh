#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/contributor-role.md -- verify the exact named human and effective role in a supplied Fleet receipt.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/contributor-report-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat > "$w/write" <<'JSON'
{
  "schema":"fleet/v1","command":"preflight","generated":"2026-12-05T17:00:00Z","execution_authority":"none",
  "repository":"o/port","repository_id":42,"thread_kind":"pull","thread_number":17,"thread_id":78,
  "thread_url":"https://github.com/o/port/pull/17","actor_login":"alice","actor_id":9007199254740993,
  "actor_type":"User","author_association":"COLLABORATOR","role_status":"observed","effective_role":"write",
  "grant_source":"unproven","direct_push":"unproven"
}
JSON
run() {
 fixture=$1;want=$2;verdict=$3;mark=$4;role=${5:-write};status=0
 hash=$(shasum -a 256 < "$w/$fixture" | cut -c1-64)
 sh "$here/scripts/policy/remote.sh" contributor-report --repo o/port --thread pull:17 --actor alice \
  --actor-id 9007199254740993 --expected-role "$role" --readback-sha256 "$hash" < "$w/$fixture" > "$w/report" || status=$?
 [ "$status" = "$want" ] && sh "$here/scripts/policy/format.sh" validate "$w/report" &&
 awk -F '\t' -v verdict="$verdict" '$1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="result" && $2=="contributor-role" && $3==verdict {found++}
 END{exit found!=1 || authority!=1}' "$w/report" &&
 grep -Fq "$mark" "$w/report" || { printf 'FAIL: %s expected %s (%s), got %s\n' "$fixture" "$want" "$mark" "$status";cat "$w/report";exit 1; }
}
run write 0 pass 'matches the expected repository role write'
sed 's/"COLLABORATOR"/"MEMBER"/;s/"effective_role":"write"/"effective_role":"maintain"/' "$w/write" > "$w/maintain"
run maintain 0 pass 'matches the expected repository role maintain' maintain
grep "$(printf 'identity\tauthor-association\tMEMBER')" "$w/report" >/dev/null
run maintain 1 fail 'observed effective role maintain differs from expected write'
sed 's/"role_status":"observed","effective_role":"write"/"role_status":"denied"/' "$w/write" > "$w/denied"
run denied 2 blocked 'effective role observation is denied'
grep "$(printf 'identity\tauthor-association\tCOLLABORATOR')" "$w/report" >/dev/null
sed 's/"actor_id":9007199254740993/"actor_id":9007199254740992/' "$w/write" > "$w/adjacent-id"
run adjacent-id 2 blocked 'exact human actor'
sed 's/"actor_type":"User"/"actor_type":"Bot"/' "$w/write" > "$w/bot"
run bot 2 blocked 'exact human actor'
sed 's@github.com/o/port/pull/17@github.com/o/another/pull/17@' "$w/write" > "$w/foreign-url"
run foreign-url 2 blocked 'exact repository and thread'
sed 's/"direct_push":"unproven"/"direct_push":"allowed"/' "$w/write" > "$w/bypass"
run bypass 2 blocked 'unproven grant source and direct push'
sed 's/"effective_role":"write"/"effective_role":"custom-maintainer"/' "$w/write" > "$w/custom"
run custom 2 blocked 'supported built-in repository role'
printf 'PASS: policy-contributor-report\n'
