#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- source-bound symbolic queue identity and cancellation checks cover every declared event, without guessing unknown refs or caller context.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-concurrency.XXXXXX");trap 'rm -rf "$w"' EXIT
cat > "$w/original" <<'WORKFLOW'
on: [push, pull_request, workflow_dispatch]
concurrency:
  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: ':'
WORKFLOW
cp "$w/original" "$w/workflow"
sed 's/^  group:.*/  group: shared-release/' "$w/original" > "$w/workflow"
run() {
 want=$1;name=$2;rm -f "$w/model" "$w/report" "$w/catalog"
 sh "$here/scripts/policy/workflow/model.sh" read "$w/workflow" --out "$w/model"
 rc=0;sh "$here/scripts/policy/workflow/model.sh" concurrency --model "$w/model" --out "$w/report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: concurrency $name exit $rc, want $want";cat "$w/error";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/report" ] || { echo 'FAIL: unsupported proof published a report';exit 1; }
 else
  sh "$here/scripts/policy/format.sh" validate "$w/report"
  sh "$here/scripts/policy/workflow/model.sh" concurrency --catalog --model "$w/model" --out "$w/catalog"
 fi
}
run 1 shared-group
cp "$w/original" "$w/workflow";run 0 canonical
# spec: scripts/policy/workflow/concurrency-check.awk -- the optional provider queue mode must support required PR cancellation.
queue_mode() {
 awk -v mode="$1" '/^  cancel-in-progress:/ {print "  queue: " mode} {print}' "$w/original" > "$w/workflow"
}
queue_mode single;run 0 explicit-single-queue
queue_mode max;run 1 maximum-queue-cannot-replace-pr
awk -F '\t' '$1=="result" && $3=="fail" && $4=="pull_request" && $5~/required PR cancellation/ {n++} END{exit n!=1}' "$w/report"
queue_mode other;run 2 unsupported-queue-mode
queue_mode '${{ vars.QUEUE_MODE }}';run 2 computed-queue-mode
sed "s/^  group:.*/  group: \${{ format('release-{0}', github.event_name == 'pull_request' \&\& github.ref || github.run_id) }}/" "$w/original" > "$w/workflow"
run 0 formatted
sed 's/^  cancel-in-progress:.*/  cancel-in-progress: true/' "$w/original" > "$w/workflow";run 1 cancellable-publish
sed "s/\[push, pull_request, workflow_dispatch\]/[push, pull_request, workflow_dispatch, pull_request_target]/;s/^  cancel-in-progress:.*/  cancel-in-progress: \${{ github.event_name == 'pull_request' || github.event_name == 'pull_request_target' }}/" "$w/original" > "$w/workflow"
run 1 target-is-not-pr
sed 's/^  group:.*/  group: release-${{ github.ref }}-${{ github.run_id }}/' "$w/original" > "$w/workflow";run 2 unknown-queue-ref
sed 's/^  group:.*/  group: release-${{ inputs.group }}/' "$w/original" > "$w/workflow";run 2 unknown-input
sed 's/^on:.*/on: workflow_call/' "$w/original" > "$w/workflow";run 2 open-caller-context
sed 's/^  group:.*/  group: release-${{ github.event_name == '\''pull_request'\'' \&\& github.ref || format('\''1{0}'\'', github.run_id) }}/' "$w/original" > "$w/workflow";run 0 fixed-numeric-prefix
sed 's/^  group:.*/  group: ${{ github.event_name == '\''pull_request'\'' \&\& github.ref || format('\''{0}{1}'\'', github.event_name == '\''push'\'' \&\& '\''1'\'' || '\''11'\'', github.run_id) }}/' "$w/original" > "$w/workflow"
run 2 cross-event-numeric-ambiguity
cat > "$w/workflow" <<'WORKFLOW'
on: [push, pull_request, workflow_dispatch]
concurrency:
  group: release-${{ github.event_name == 'pull_request' && github.ref || format('refs/pull/{0}/merge', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: ':'
WORKFLOW
run 2 shared-pr-and-release-namespace
grep -q 'cannot prove PR and non-PR concurrency groups are distinct' "$w/error"
cp "$w/workflow" "$w/shared-namespace"
sed "s|refs/pull/{0}/merge|REFS/PULL/{0}/MERGE|" "$w/shared-namespace" > "$w/workflow"
run 2 shared-pr-and-release-namespace-different-case
sed "s|refs/pull/{0}/merge|run-{0}|" "$w/shared-namespace" > "$w/workflow"
run 0 separate-pr-and-release-prefixes
sed 's/^  group:.*/  group: release-${{ github.event_name == '\''pull_request'\'' \&\& github.ref || github[(github.event_name == '\''push'\'' \&\& '\''actor'\'' || '\''run_id'\'')] || github.run_id }}/' "$w/original" > "$w/workflow"
run 2 computed-queue-property
cp "$w/original" "$w/workflow"
cat >> "$w/workflow" <<'WORKFLOW'
  package:
    runs-on: ubuntu-latest
    concurrency:
      group: release-${{ github.run_id }}
      cancel-in-progress: true
    steps:
      - run: ':'
WORKFLOW
run 2 job-overlaps-release-namespace
grep -Fq 'cannot prove job concurrency is separate from release run groups at $/jobs/package/concurrency' "$w/error"
cp "$w/workflow" "$w/job-concurrency"
sed 's|^      group: release-[$]|      group: RELEASE-$|' "$w/job-concurrency" > "$w/workflow"
run 2 job-namespace-is-case-insensitive
sed 's|^      group: release-[$].*|      group: release-refs/pull/123/merge|' "$w/job-concurrency" > "$w/workflow"
run 2 job-overlaps-pr-namespace
grep -Fq 'cannot prove job concurrency is separate from release PR groups at $/jobs/package/concurrency' "$w/error"
sed 's|^      group: release-[$].*|      group: release-test-${{ matrix.part }}|' "$w/job-concurrency" > "$w/workflow"
run 0 unrelated-job-expression-prefix
sed 's|^      group: release-[$].*|      group: release-|' "$w/job-concurrency" > "$w/workflow"
run 0 short-literal-job-name
awk '/^    concurrency:$/ {print "    concurrency: build-test"; skip=2; next} skip {skip--; next} {print}' "$w/job-concurrency" > "$w/workflow"
run 0 unrelated-job-scalar
sed 's|^      group: release-[$].*|      group: ${{ inputs.queue }}|' "$w/job-concurrency" > "$w/workflow"
run 2 job-group-unknown-prefix

cp "$w/original" "$w/workflow";run 0 complete
awk -F '\t' '$1=="result" {seen[$4]++;if($3!="pass")bad=1;n++} END{exit bad || n!=3 || seen["push"]!=1 || seen["pull_request"]!=1 || seen["workflow_dispatch"]!=1}' "$w/report" || { echo 'FAIL: event coverage is incomplete';exit 1; }
catalog_hash=$(shasum -a 256 < "$w/catalog" | cut -c1-64)
consumer() {
 rc=0;awk -v catalog_hash="$catalog_hash" -v expected_exit="$1" -f "$here/scripts/policy/workflow/concurrency-result.awk" "$w/catalog" "$2" > "$w/consumer-out" 2> "$w/consumer-error" || rc=$?
 [ "$rc" = "$3" ] || { echo "FAIL: independent case consumer exit $rc, want $3";cat "$w/consumer-error";exit 1; }
}
consumer 0 "$w/report" 0
awk -F '\t' 'BEGIN{OFS="\t"} $1=="result" && $4=="push" {next} $1=="end" {$2=n} {print;if(NR>1 && $1!="end")n++}' "$w/report" > "$w/dropped"
sh "$here/scripts/policy/format.sh" validate "$w/dropped"
consumer 0 "$w/dropped" 2
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="source-sha256" {$3=sprintf("%064d",0)} {print}' "$w/report" > "$w/stale"
consumer 0 "$w/stale" 2
consumer 1 "$w/report" 2
printf 'PASS: policy-workflow-concurrency\n'
