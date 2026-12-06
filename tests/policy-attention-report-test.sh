#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/reply-suggested-only.md -- imported attention output carries draft text and no posting authority.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
policy=$scripts/policy
# spec: scripts/policy/registry.tsv -- supplied drafts have a visible read-only scope.
sh "$scripts/policy-check.sh" --list | awk -F '\t' '
 $1=="reply-suggested-only" && $2=="implemented" &&
 $3=="bound-issue-or-pr-and-draft-text-without-execution-authority" {found++}
 END{exit found!=1}
'
# spec: scripts/policy/registry.tsv -- verify the public receiver scope for typed, supplied evidence.
sh "$scripts/policy-check.sh" --list | awk -F '\t' '
 $1=="stuck-renovate-diagnosed" && $2=="implemented" && $3=="matched-open-pull-and-provider-check-head-or-conflict" {found++}
 END{exit found!=1}
'
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-attention.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/fleet.json" <<'JSON'
{
 "schema":"fleet/v1","command":"attention","generated":"2026-12-05T09:00:00Z",
 "checked":{"repos":2,"prs":1,"issues":2,"runs":1},
 "findings":[
  {"repo":"widget","item":"widget#8","url":"https://github.com/Mavergreen/widget/pull/8",
   "kind":"stuck-pr","since":"2026-12-03T00:00:00Z","why":"Verify Swift tarball pins failed","fix":"Review the failing check",
   "pull_request_author":"renovate[bot]","blocker":"failed-current-head-check",
   "blocker_evidence":{"head":"cccccccccccccccccccccccccccccccccccccccc","base":"main",
     "check_id":301,"check_head":"cccccccccccccccccccccccccccccccccccccccc",
     "check_name":"Verify Swift tarball pins","conclusion":"failure"}},
  {"repo":"other","item":"other#9","url":"https://github.com/Mavergreen/other/issues/9",
   "kind":"needs-reply","since":"2026-12-03T00:00:00Z","why":"contributor spoke last","fix":"Suggested reply: other repository"},
  {"repo":"widget","item":"widget#2","url":"https://github.com/Mavergreen/widget/issues/2",
   "kind":"needs-reply","since":"2026-12-04T00:00:00Z","why":"contributor spoke last",
   "fix":"Suggested reply: “Thanks for following up on the 100% reproducible issue.”"}
 ]
}
JSON
run() { sh "$policy/remote.sh" attention-report --repo Mavergreen/widget; }
run < "$w/fleet.json" > "$w/report"
sh "$policy/format.sh" validate "$w/report"
shasum -a 256 < "$w/fleet.json" > "$w/hash"
read -r digest rest < "$w/hash"
awk -F '\t' -v input="$digest" '
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="identity" && $2=="input-sha256" && $3==input {hash++}
 $1=="result" {results++}
 $1=="result" && $2=="reply-suggested-only" && $3=="pass" &&
 $4=="https://github.com/Mavergreen/widget/issues/2" && $5=="contributor spoke last" &&
 $6~/^Suggested reply: .*100%25 reproducible issue/ {draft++}
 END{exit !(authority==1 && hash==1 && results==1 && draft==1)}
' "$w/report" || { cat "$w/report";exit 1; }
sh "$policy/remote.sh" attention-report --repo Mavergreen/widget --finding renovate-diagnosis < "$w/fleet.json" > "$w/renovate"
sh "$policy/format.sh" validate "$w/renovate"
awk -F '\t' '
 $1=="result" {results++}
 $1=="result" && $2=="stuck-renovate-diagnosed" && $3=="pass" &&
 $4=="https://github.com/Mavergreen/widget/pull/8" &&
 $5~/^Provider check Verify Swift tarball pins reported failure/ && $5~/head=cccccccccccccccccccccccccccccccccccccccc/ &&
 $5~/check=301/ && $6=="Review the failing check" {diagnosed++}
 END{exit !(results==1 && diagnosed==1)}
' "$w/renovate" || { cat "$w/renovate";exit 1; }
# spec: scripts/policy/attention-report.awk -- check identity comes from matching typed evidence rather than the supplied prose.
sed 's/"why":"Verify Swift tarball pins failed"/"why":"An unrelated compile check failed"/' "$w/fleet.json" > "$w/conflicting"
sh "$policy/remote.sh" attention-report --repo Mavergreen/widget --finding renovate-diagnosis < "$w/conflicting" > "$w/typed"
sh "$policy/format.sh" validate "$w/typed"
awk -F '\t' '
 $1=="result" && $2=="stuck-renovate-diagnosed" && $3=="pass" &&
 $5~/^Provider check Verify Swift tarball pins reported failure/ &&
 $5!~/unrelated compile/ && $6=="Review the failing check" {verified++}
 END{exit verified!=1}
' "$w/typed" || { echo 'FAIL: diagnosis advertised supplied prose instead of its typed check';exit 1; }
sed 's/"check_name":"Verify Swift tarball pins"/"check_name":"Named\\ncheck"/' "$w/fleet.json" > "$w/escaped"
sh "$policy/remote.sh" attention-report --repo Mavergreen/widget --finding renovate-diagnosis < "$w/escaped" > "$w/typed"
sh "$policy/format.sh" validate "$w/typed"
grep -Fq 'Provider check Named%0Acheck reported failure' "$w/typed"
# spec: scripts/policy/explain/stuck-renovate-diagnosed.md -- conflict and approval use distinct provider evidence.
for diagnosis in merge-conflict workflow-approval-required;do
 case "$diagnosis" in
  merge-conflict) sed 's/failed-current-head-check/merge-conflict/;s/"base":"main",/"base":"main"}},/;/"check_id"/d;/"check_name"/d' "$w/fleet.json" > "$w/change";;
  workflow-approval-required) sed 's/failed-current-head-check/workflow-approval-required/;s/"conclusion":"failure"/"conclusion":"action_required"/' "$w/fleet.json" > "$w/change";;
 esac
 sh "$policy/remote.sh" attention-report --repo Mavergreen/widget --finding renovate-diagnosis < "$w/change" > "$w/confirmed"
 sh "$policy/format.sh" validate "$w/confirmed"
 awk -F '\t' '$1=="result" && $2=="stuck-renovate-diagnosed" && $3=="pass" {found++} END{exit found!=1}' "$w/confirmed"
 case "$diagnosis" in
  merge-conflict) grep -Fq 'Fleet reports a merge conflict [head=' "$w/confirmed";;
  workflow-approval-required) grep -Fq 'Provider check Verify Swift tarball pins reported action_required' "$w/confirmed";;
 esac
done
for change in human-author no-blocker legacy-unbound wrong-check-head invalid-conclusion blank-check-name;do
 case "$change" in
  human-author) sed 's/renovate\[bot\]/maintainer/' "$w/fleet.json" > "$w/change";;
  no-blocker) sed 's/,"blocker":"failed-current-head-check"//' "$w/fleet.json" > "$w/change";;
  legacy-unbound) sed '/"blocker_evidence"/d;/"check_id"/d;/"check_name"/d;s/"blocker":"failed-current-head-check",/"blocker":"failed-current-head-check"},/' "$w/fleet.json" > "$w/change";;
  wrong-check-head) sed 's/"check_head":"cccccccccccccccccccccccccccccccccccccccc"/"check_head":"dddddddddddddddddddddddddddddddddddddddd"/' "$w/fleet.json" > "$w/change";;
  invalid-conclusion) sed 's/"conclusion":"failure"/"conclusion":"cancelled"/' "$w/fleet.json" > "$w/change";;
  blank-check-name) sed 's/"check_name":"Verify Swift tarball pins"/"check_name":"   "/' "$w/fleet.json" > "$w/change";;
 esac
 status=0
 sh "$policy/remote.sh" attention-report --repo Mavergreen/widget --finding renovate-diagnosis < "$w/change" > "$w/blocked" || status=$?
 [ "$status" = 2 ] || exit 1
 awk -F '\t' '$1=="result" && $2=="stuck-renovate-diagnosed" && $3=="blocked" {found=1} END{exit !found}' "$w/blocked"
done
# spec: scripts/policy/explain/reply-suggested-only.md -- missing or denied evidence cannot prove that nobody is waiting.
for change in wrong-repo wrong-item whitespace-draft operation-payload duplicate-field no-draft unread;do
 case "$change" in
  wrong-repo) sed 's@Mavergreen/widget/issues/2@another/widget/issues/2@' "$w/fleet.json" > "$w/change";;
  wrong-item) sed 's/"item":"widget#2"/"item":"widget#3"/' "$w/fleet.json" > "$w/change";;
  whitespace-draft) sed 's/Suggested reply: “Thanks for following up on the 100% reproducible issue.”/Suggested reply: “  ”/' "$w/fleet.json" > "$w/change";;
  operation-payload) sed 's/"kind":"needs-reply"/"operation":"post-comment","kind":"needs-reply"/' "$w/fleet.json" > "$w/change";;
  duplicate-field) sed 's/"schema":"fleet\/v1"/"schema":"fleet\/v1","schema":"fleet\/v1"/' "$w/fleet.json" > "$w/change";;
  no-draft) sed 's/"kind":"needs-reply"/"kind":"red-workflow"/g' "$w/fleet.json" > "$w/change";;
  unread) sed 's/"kind":"stuck-pr"/"kind":"cannot-read"/' "$w/fleet.json" > "$w/change";;
 esac
 status=0;run < "$w/change" > "$w/rejected" 2> "$w/error" || status=$?
 [ "$status" = 2 ] || { echo "FAIL: expected blocked or invalid $change";cat "$w/rejected";exit 1; }
 case "$change" in
  no-draft|unread)
   sh "$policy/format.sh" validate "$w/rejected"
   awk -F '\t' '$1=="result" && $2=="reply-suggested-only" && $3=="blocked" {found=1} END{exit !found}' "$w/rejected";;
  *)[ ! -s "$w/rejected" ];;
 esac
done
# spec: scripts/policy/attention-report.awk -- selected findings cannot exceed their producer's checked inventory.
for counter in repos issues prs;do
 sed "s/\"$counter\":[0-9]*/\"$counter\":0/" "$w/fleet.json" > "$w/change"
 status=0
 if [ "$counter" = prs ];then
  rule=stuck-renovate-diagnosed
  sh "$policy/remote.sh" attention-report --repo Mavergreen/widget --finding renovate-diagnosis < "$w/change" > "$w/blocked" || status=$?
 else
  rule=reply-suggested-only
  run < "$w/change" > "$w/blocked" || status=$?
 fi
 [ "$status" = 2 ] || { echo "FAIL: accepted selected finding with zero checked $counter";exit 1; }
 sh "$policy/format.sh" validate "$w/blocked"
 awk -F '\t' -v rule="$rule" '
  $1=="result" {total++}
  $1=="result" && $2==rule && $3=="blocked" && $5~/checked observation totals/ {blocked++}
  END {exit total!=1 || blocked!=1}
 ' "$w/blocked"
done
# spec: scripts/policy/attention-report.awk -- PR drafts are collected through the separate issues endpoint.
cat > "$w/pr-reply.json" <<'JSON'
{
 "schema":"fleet/v1","command":"attention","generated":"2026-12-05T09:00:00Z",
 "checked":{"repos":1,"prs":0,"issues":0,"runs":0},
 "findings":[{"repo":"widget","item":"widget#2","url":"https://github.com/Mavergreen/widget/pull/2",
 "kind":"needs-reply","since":"2026-12-04T00:00:00Z","why":"contributor spoke last",
 "fix":"Suggested reply: Thanks for following up."}]
}
JSON
run < "$w/pr-reply.json" > "$w/report"
sh "$policy/format.sh" validate "$w/report"
awk -F '\t' '$1=="result" && $2=="reply-suggested-only" && $3=="pass" && $4~/pull\/2$/ {n++} END{exit n!=1}' "$w/report"
printf '%s\n' 'PASS: policy-attention-report Fleet attention drafts remain scoped report evidence'
