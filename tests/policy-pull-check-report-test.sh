#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/branch-checks-real.md -- the supplied preflight evidence joins the protected context to an actual PR job.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
policy=$here/scripts/policy
# spec: scripts/policy/registry.tsv -- the public list names the supplied-report scope.
sh "$here/scripts/policy-check.sh" --list | awk -F '\t' '
 $1=="branch-checks-real" && $2=="implemented" && $3=="matched-main-context-app-and-current-pr-job-outcome" {found++}
 END{exit found!=1}
'
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-pull-check.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/report.json" <<'JSON'
{
 "schema":"fleet/v1","command":"preflight","generated":"2026-12-05T16:55:48Z","execution_authority":"none",
 "repository":"Mavergreen/container-tools","repository_id":1296423061,"pull_number":84,"context":"version-check",
 "head_revision":"def3be4a04bed8994582ad46994d6eba299d95c7",
 "base_revision":"13787ad40167c44664e6c1a75811b4c370e8ce22",
 "test_merge":"f18709b13a8432a9520edcd7e166decf83acff0f",
 "state":"observed-applicable-job","reason":"bound-current-pull-workflow-job",
 "jobs":[{"context":"version-check","app_id":15368,"check_id":145079083310,"check_suite_id":128030315487,
  "run_id":47344075992,"run_attempt":1,"job_id":145079083310,
  "workflow":".github/workflows/release.yml",
  "workflow_sha256":"5f6f9f35ce0b0589631505cdc407e63645dbfae4efc2fff4f182609a18b613ff"}],
 "attempt_evidence":{"referenced_workflows":[],"steps":[{"name":"Install Shipyard","number":3,"status":"completed","conclusion":"failure"}],
  "job_status":"completed","job_conclusion":"failure"},
 "classic_protection":{"branch_revision":"13787ad40167c44664e6c1a75811b4c370e8ce22",
  "context":"version-check","app_id":15368,"enforcement":"non_admins","locator":"/repos/Mavergreen/container-tools/branches/main"},
 "protection_reason":"same-current-app-bound-context"
}
JSON
head=def3be4a04bed8994582ad46994d6eba299d95c7
base=13787ad40167c44664e6c1a75811b4c370e8ce22
run() {
 sh "$policy/remote.sh" pull-check-report --repo Mavergreen/container-tools --pull-request 84 \
  --expected-head "$head" --expected-base "$base" --check-context version-check
}
run < "$w/report.json" > "$w/out"
sh "$policy/format.sh" validate "$w/out"
awk -F '\t' '
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="result" && $2=="branch-checks-real" && $3=="pass" && $4=="https://github.com/Mavergreen/container-tools/pull/84" &&
 $5~/version-check/ && $5~/app=15368/ && $5~/job=145079083310/ && $5~/conclusion=failure/ {result++}
 END{exit !(authority==1 && result==1)}
' "$w/out"
for change in skipped cancelled wrong-app wrong-context wrong-job overflow-job moved-base changed-head unverified;
do
 case "$change" in
  skipped|cancelled) sed "s/\"job_conclusion\":\"failure\"/\"job_conclusion\":\"$change\"/" "$w/report.json" > "$w/candidate";;
  wrong-app) sed 's/"app_id":15368,"enforcement"/"app_id":42,"enforcement"/' "$w/report.json" > "$w/candidate";;
  wrong-context) sed 's/"context":"version-check","app_id":15368,"enforcement"/"context":"build","app_id":15368,"enforcement"/' "$w/report.json" > "$w/candidate";;
  wrong-job) sed 's/"job_id":145079083310/"job_id":5/' "$w/report.json" > "$w/candidate";;
  overflow-job) sed 's/"check_id":145079083310/"check_id":9007199254740992/;s/"job_id":145079083310/"job_id":9007199254740993/' "$w/report.json" > "$w/candidate";;
  moved-base) sed 's/"branch_revision":"13787ad40167c44664e6c1a75811b4c370e8ce22"/"branch_revision":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"/' "$w/report.json" > "$w/candidate";;
  changed-head) sed 's/"head_revision":"def3be4a04bed8994582ad46994d6eba299d95c7"/"head_revision":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"/' "$w/report.json" > "$w/candidate";;
  unverified) sed 's/"state":"observed-applicable-job"/"state":"unverified"/' "$w/report.json" > "$w/candidate";;
 esac
 rc=0;run < "$w/candidate" > "$w/out" || rc=$?
 [ "$rc" = 2 ] || { echo "FAIL: unexpectedly accepted $change";exit 1; }
 sh "$policy/format.sh" validate "$w/out"
 awk -F '\t' '$1=="result" && $2=="branch-checks-real" && $3=="blocked" {n++} END{exit n!=1}' "$w/out"
done
valid_head=$head;valid_base=$base
for revision in head base;do
 head=$valid_head;base=$valid_base
 case "$revision" in
  head)original=$head;head=":${head#?}";candidate=$head;;
  base)original=$base;base=":${base#?}";candidate=$base;;
 esac
 sed "s/$original/$candidate/g" "$w/report.json" > "$w/candidate"
 rc=0;run < "$w/candidate" > "$w/out" || rc=$?
 [ "$rc" = 2 ] && [ ! -s "$w/out" ] || {
  echo "FAIL: did not reject malformed expected $revision revision";exit 1;
 }
done
printf '%s\n' 'PASS: policy-pull-check-report'
