#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/repo-bootstrap-branch.md -- bind supplied before-main branch samples and the complete committed workflow set.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/bootstrap-before-main-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
r=$w/repo; repo=o/port; ref=refs/heads/first-push
mkdir -p "$r/.github/workflows"
git -C "$r" init -q
git -C "$r" remote add origin "https://github.com/$repo.git"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on:
  push:
    branches: [first-push]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: echo build
YAML
sed 's/first-push/main/' "$r/.github/workflows/ci.yml" > "$r/.github/workflows/release.yml"
commit() {
 git -C "$r" add .
 git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm "$1"
 revision=$(git -C "$r" rev-parse HEAD)
}
commit pre-main
ci_sha=$(shasum -a 256 < "$r/.github/workflows/ci.yml" | cut -c1-64)
release_sha=$(shasum -a 256 < "$r/.github/workflows/release.yml" | cut -c1-64)
now=$(date -u +%s)
cat > "$w/positive" <<JSON
{
  "schema":"fleet/v1","command":"preflight","generated":"2026-12-05T00:00:00Z",
  "execution_authority":"none","bootstrap_evidence_kind":"before-main/v1",
  "repository":"$repo","repository_id":17,"ref":"$ref","revision":"$revision",
  "collection_started_epoch":$now,"collection_finished_epoch":$now,
  "status":"pass","reason":"applicable-bootstrap-workflows-succeeded",
  "before_refs":{"repository_id":17,"bootstrap_ref":"$ref","default_ref":"$ref","revision":"$revision","main_present":false},
  "after_refs":{"repository_id":17,"bootstrap_ref":"$ref","default_ref":"$ref","revision":"$revision","main_present":false},
  "workflows":[
    {"repository":"$repo","repository_id":17,"ref":"$ref","revision":"$revision",
     "workflow":".github/workflows/ci.yml","workflow_sha256":"$ci_sha","status":"pass",
     "reason":"matching-bootstrap-push-succeeded","run_id":9007199254740993,"run_attempt":2,"successful_jobs":[9007199254740993,9007199254740992]},
    {"repository":"$repo","repository_id":17,"ref":"$ref","revision":"$revision",
     "workflow":".github/workflows/release.yml","workflow_sha256":"$release_sha","status":"not-applicable","reason":"workflow-excludes-bootstrap-push"}
  ]
}
JSON
run() {
 fixture=$1;want=$2;verdict=$3;mark=$4;status=0
 hash=$(shasum -a 256 < "$w/$fixture" | cut -c1-64)
 sh "$here/scripts/policy/remote.sh" bootstrap-report --root "$r" --repo "$repo" --ref "$ref" \
  --revision "$revision" --readback-sha256 "$hash" < "$w/$fixture" > "$w/report" || status=$?
 [ "$status" = "$want" ] && sh "$here/scripts/policy/format.sh" validate "$w/report" &&
 awk -F '\t' -v verdict="$verdict" '$1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="result" && $2=="repo-bootstrap-branch" && $3==verdict {found++}
 END{exit found!=1 || authority!=1}' "$w/report" &&
 grep -Fq "$mark" "$w/report" || { printf 'FAIL: %s expected %s (%s), got %s\n' "$fixture" "$want" "$mark" "$status";cat "$w/report";exit 1; }
}
run positive 0 pass 'applicable pre-main push workflows succeeded'
sed '/"after_refs":/s/"main_present":false/"main_present":true/' "$w/positive" > "$w/main-exists"
run main-exists 2 blocked 'main absence'
sed '/"after_refs":/d' "$w/positive" > "$w/no-final-sample"
run no-final-sample 2 blocked 'main absence'
sed "s/\"collection_started_epoch\":$now/\"collection_started_epoch\":$((now-601))/" "$w/positive" > "$w/stale"
run stale 2 blocked 'collection time'
sed '/"after_refs":/s/"repository_id":17/"repository_id":18/' "$w/positive" > "$w/other-repo"
run other-repo 2 blocked 'main absence'
sed 's/"successful_jobs":\[[^]]*\]/"successful_jobs":[9007199254740993,9007199254740993]/' "$w/positive" > "$w/duplicate-job"
run duplicate-job 2 blocked 'successful jobs'
sed "s/\"workflow_sha256\":\"$ci_sha\"/\"workflow_sha256\":\"$release_sha\"/" "$w/positive" > "$w/other-source"
run other-source 2 blocked 'committed workflow inventory'
sed -e 's/"status":"pass"/"status":"not-applicable"/g' -e 's/"matching-bootstrap-push-succeeded"/"workflow-excludes-bootstrap-push"/' "$w/positive" > "$w/fake-exclusion"
run fake-exclusion 2 blocked 'applicable pre-main push'
awk '
 /^    [{]"repository":/ {row++}
 row==2 && /^  []]/ {row=3}
 row!=2 {if(/matching-bootstrap-push-succeeded/)sub(/,$/,"");print}
' "$w/positive" > "$w/missing-workflow"
run missing-workflow 2 blocked 'committed workflow inventory'
sed 's/"execution_authority":"none"/"execution_authority":"write"/' "$w/positive" > "$w/request-write"
run request-write 2 blocked 'supplied Fleet bootstrap'
first_revision=$revision
sed 's/first-push/main/' "$r/.github/workflows/ci.yml" > "$w/excluded-ci"
cp "$w/excluded-ci" "$r/.github/workflows/ci.yml"
commit excluded
awk -v original="$first_revision" -v new="$revision" -v sha="$ci_sha" -v excluded="$release_sha" '
 /"workflow":".github\/workflows\/ci.yml"/ {gsub(sha,excluded);gsub(/"status":"pass"/,"\"status\":\"not-applicable\"")}
 /"reason":"matching-bootstrap-push-succeeded"/ {$0="     \"reason\":\"workflow-excludes-bootstrap-push\"},"}
 /"reason":"applicable-bootstrap-workflows-succeeded"/ {gsub(/"pass"/,"\"not-applicable\"");gsub(/applicable-bootstrap-workflows-succeeded/,"no-workflows-trigger-on-bootstrap-push")}
 {gsub(original,new);print}
' "$w/positive" > "$w/excluded"
run excluded 2 blocked 'no committed workflow applies'
printf 'PASS: policy-bootstrap-before-main\n'
