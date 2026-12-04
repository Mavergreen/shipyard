#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- reviewed operation roles constrain eligible publication, proof ordering, forced rebuilds and scan attempts in explicit complete scenarios.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-contracts.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/release.yml" <<'YAML'
on: [push, pull_request, workflow_dispatch]
concurrency:
  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: build
      - run: portable-test
      - run: artifact-test
      - if: inputs.publish
        run: sign
      - if: always() && inputs.publish
        run: scan
      - if: inputs.publish
        run: smoke
      - if: inputs.publish
        run: publish
YAML
printf 'Review classifies opaque fixture commands; this is not real product behavior proof.\n' > "$r/workflow-review.txt"
review() {
 sha=$(shasum -a 256 < "$r/.github/workflows/release.yml" | cut -c1-64)
 { printf 'schema\tshipyard-workflow-contracts/v1\nidentity\tsource-path\t.github/workflows/release.yml\nidentity\tsource-sha256\t%s\n' "$sha"
  i=0;for role in "${build_role:-build}" "${portable_role:-portable-proof}" artifact-proof sign key-scan modern-smoke publish;do if [ "$role" = publish ] && [ "${separate_publish:-no}" = yes ];then
   printf 'operation\tpublish\t0\tpublish\treviewed-product\n'
  else printf 'operation\tbuild\t%s\t%s\treviewed-product\n' "$i" "$role";fi;i=$((i+1));done
  printf 'end\t9\n'; } > "$r/workflow-contracts.tsv"
 sha=$(shasum -a 256 < "$r/workflow-contracts.tsv" | cut -c1-64)
 printf 'workflow-contracts.tsv\t%s\tproduct-specific\tclassifies fixture operations\tworkflow-review.txt\twhen workflow or roles change\t-\t-\n' "$sha" > "$r/compatibility-decisions.tsv"
 git -C "$r" add .
}
cat > "$w/contexts" <<'JSON'
{"cases":[
 {"name":"pr","context":{"github":{"event_name":"pull_request","ref":"refs/pull/1/merge","run_id":"7"},"inputs":{"publish":false}},"policy":{"publish":false,"reuse":false,"required_roles":["build","portable-proof","artifact-proof"]},"cancelled":false,"outcomes":{"build":"success"},"outputs":{},"step_outcomes":{"build":["success","success","success","success","success","success","success"]},"step_outputs":{}},
 {"name":"shipping-main","context":{"github":{"event_name":"push","ref":"refs/heads/main","run_id":"7"},"inputs":{"publish":true}},"policy":{"publish":true,"reuse":false,"required_roles":["build","portable-proof","artifact-proof","modern-smoke"]},"cancelled":false,"outcomes":{"build":"success"},"outputs":{},"step_outcomes":{"build":["success","success","success","success","success","success","success"]},"step_outputs":{}}
]}
JSON
S=$here/scripts/policy/workflow/model.sh
run() {
 want=$1;name=$2
 review
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$S" read "$r/.github/workflows/release.yml" --out "$w/$name.model"
 rc=0;sh "$S" evaluate --model "$w/$name.model" --contexts "$w/contexts" --scope workflow-contracts --root "$r" --snapshot "$w/$name.snapshot" --contracts workflow-contracts.tsv --out "$w/$name.results" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
}
run 0 valid
cp "$w/contexts" "$w/original-contexts"
cp "$r/.github/workflows/release.yml" "$w/original"
# spec: scripts/policy/workflow/proof-library.awk -- feedback must actually select its declared proofs even when no publisher is eligible.
for feedback in same-repo-pr fork-pr nonshipping-main branch-push;do
 event=pull_request;ref=refs/pull/1/merge;fork=false
 case "$feedback" in fork-pr)fork=true;;nonshipping-main)event=push;ref=refs/heads/main;;branch-push)event=push;ref=refs/heads/topic;;esac
 printf '{"cases":[{"name":"%s","context":{"github":{"event_name":"%s","ref":"%s","run_id":"7","event":{"pull_request":{"head":{"repo":{"fork":%s}}}}},"inputs":{"publish":false}},"policy":{"publish":false,"reuse":false,"required_roles":["build","portable-proof","artifact-proof"]},"cancelled":false,"outcomes":{"build":"success"},"outputs":{},"step_outcomes":{"build":["success","success","success","success","success","success","success"]},"step_outputs":{}}]}\n' "$feedback" "$event" "$ref" "$fork" > "$w/contexts"
 for operation in build portable-test artifact-test;do
  awk -v operation="$operation" '$0=="      - run: " operation {print "      - if: inputs.publish";print "        run: " operation;next} {print}' "$w/original" > "$r/.github/workflows/release.yml"
  run 1 "$feedback-missing-$operation"
  awk -F '\t' -v scenario="$feedback" '$1=="verdict" && $2=="feedback-required-proof" && $3==scenario && $5=="fail" {found=1} END{exit !found}' "$w/$feedback-missing-$operation.results" || { echo 'FAIL: unrelated verdict hid missing feedback proof';exit 1; }
 done
 cp "$w/original" "$r/.github/workflows/release.yml"
 run 0 "$feedback-complete"
done
# spec: scripts/policy/workflow/proof-library.awk -- required feedback build/test floors cannot be removed by a weaker scenario list.
sed 's/"build","portable-proof","artifact-proof"/"artifact-proof"/' "$w/contexts" > "$w/weak-contexts"
cp "$w/weak-contexts" "$w/contexts"
for missing in build portable;do
 build_role=build;portable_role=portable-proof
 case "$missing" in build)build_role=auxiliary;;portable)portable_role=auxiliary;;esac
 run 1 "feedback-missing-$missing-role"
 awk -F '\t' '$1=="verdict" && $2=="feedback-required-proof" && $5=="fail" {found=1} END{exit !found}' "$w/feedback-missing-$missing-role.results" || exit 1
done
build_role=build;portable_role=portable-proof
# spec: scripts/policy/workflow/proof-library.awk -- ordinary failed/cancelled feedback attempts may skip subsequent dependent proofs.
for outcome in failure cancelled;do
 printf '{"cases":[{"name":"feedback-%s","context":{"github":{"event_name":"pull_request","ref":"refs/pull/1/merge","run_id":"7"},"inputs":{"publish":false}},"policy":{"publish":false,"reuse":false,"required_roles":["build","portable-proof","artifact-proof"]},"cancelled":false,"outcomes":{"build":"%s"},"outputs":{},"step_outcomes":{"build":["%s","success","success","success","success","success","success"]},"step_outputs":{}}]}\n' "$outcome" "$outcome" "$outcome" > "$w/contexts"
 run 0 "feedback-$outcome"
done
cp "$w/original-contexts" "$w/contexts"
awk 'prev && /run: publish/ {prev="      - if: false"} prev {print prev} {prev=$0} END {print prev}' "$w/original" > "$r/.github/workflows/release.yml"
run 1 publishing-scenario-must-reach-publisher
awk -F '\t' '$1=="verdict" && $2=="publish-eligible" && $3=="shipping-main" && $5=="fail" {ok=1} END{exit !ok}' "$w/publishing-scenario-must-reach-publisher.results"
sed 's/if: inputs.publish/if: true/g' "$w/original" > "$r/.github/workflows/release.yml"
run 1 pr-publishes
awk -F '\t' '$1=="verdict" && $2=="publish-eligible" && $5=="fail" {ok=1} END {exit !ok}' "$w/pr-publishes.results"
awk -F '\t' '$1=="verdict" && $2=="workflow-case-contracts" && $3=="shipping-main" && $5=="pass" {ok=1} END {exit !ok}' "$w/pr-publishes.results" || { echo 'FAIL: failing PR erased another scenario verdict';exit 1; }
shipping_context() {
 printf '{"cases":[{"name":"shipping-main","context":{"github":{"event_name":"push","ref":"refs/heads/main","run_id":"7"},"inputs":{"publish":true}},"policy":{"publish":true,"reuse":%s,"required_roles":["build","portable-proof","artifact-proof","modern-smoke"]},"cancelled":false,"outcomes":{"build":"%s"},"outputs":{},"step_outcomes":{"build":[%s]},"step_outputs":{}}]}\n' "$3" "$1" "$2" > "$w/contexts"
}
cp "$w/original" "$r/.github/workflows/release.yml"
shipping_context success '"success","failure","success","success","success","success","success"' false
awk '{print} /run: portable-test$/ {print "        continue-on-error: true"}' "$w/original" > "$r/.github/workflows/release.yml"
run 1 tolerated-proof-is-not-success
awk -F '\t' '$1=="verdict" && $2=="publish-required-proof" && $5=="fail" {ok=1} END{exit !ok}' "$w/tolerated-proof-is-not-success.results"
cp "$w/original" "$r/.github/workflows/release.yml"
shipping_context failure '"success","success","success","failure","success","success","success"' false
run 0 scan-after-failed-sign
# spec: scripts/policy/workflow/proof-library.awk -- an eligible but skipped scan does not cover a signing attempt.
shipping_context failure '"success","success","success","failure","skipped","success","success"' false
run 1 skipped-scan-after-failed-sign
awk -F '\t' '$1=="verdict" && $2=="key-scan-after-attempt" && $3=="shipping-main" && $4=="build/3" && $5=="fail" {ok=1} END {exit !ok}' "$w/skipped-scan-after-failed-sign.results"
shipping_context failure '"success","success","success","failure","failure","success","success"' false
run 0 failed-scan-still-runs-after-failed-sign
shipping_context failure '"success","success","success","skipped","skipped","failure","success"' false
run 0 skipped-sign-needs-no-cleanup
shipping_context failure '"success","success","success","failure","success","success","success"' false
sed 's/always() && inputs.publish/inputs.publish/' "$w/original" > "$r/.github/workflows/release.yml"
run 1 missing-failure-scan
awk -F '\t' '$1=="verdict" && $2=="key-scan-after-attempt" && $5=="fail" {ok=1} END {exit !ok}' "$w/missing-failure-scan.results"
shipping_context failure '"success","failure","success","success","success","success","success"' false
awk 'prev && /run: publish/ {prev="      - if: always() && inputs.publish"} prev {print prev} {prev=$0} END {print prev}' "$w/original" > "$r/.github/workflows/release.yml"
run 1 publish-outlives-proof
awk -F '\t' '$1=="verdict" && $2=="publish-required-proof" && $5=="fail" {ok=1} END {exit !ok}' "$w/publish-outlives-proof.results"
cp "$w/original" "$r/.github/workflows/release.yml"
shipping_context success '"success","success","success","success","success","success","success"' true
run 1 publishing-reuses
awk -F '\t' '$1=="verdict" && $2=="publish-rebuilds" && $5=="fail" {ok=1} END {exit !ok}' "$w/publishing-reuses.results"
cp "$w/original-contexts" "$w/contexts"
awk 'prev && /run: smoke/ {sub(/if: inputs.publish/,"if: true",prev)} prev {print prev} {prev=$0} END {print prev}' "$w/original" > "$r/.github/workflows/release.yml"
run 1 nonpublishing-smoke
awk -F '\t' '$1=="verdict" && $2=="smoke-only-publishing" && $5=="fail" {ok=1} END {exit !ok}' "$w/nonpublishing-smoke.results"
separate_publish=yes
cat > "$r/.github/workflows/release.yml" <<'YAML'
on: push
concurrency:
  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: build
      - run: portable-test
      - run: artifact-test
      - if: inputs.publish
        run: sign
      - if: always() && inputs.publish
        run: scan
      - if: inputs.publish
        run: smoke
  publish:
    needs: build
    if: inputs.publish
    runs-on: ubuntu-latest
    steps:
      - run: publish
YAML
cat > "$w/contexts" <<'JSON'
{"cases":[{"name":"shipping-main","context":{"github":{"event_name":"push","ref":"refs/heads/main","run_id":"7"},"inputs":{"publish":true}},"policy":{"publish":true,"reuse":false,"required_roles":["build","portable-proof","artifact-proof","modern-smoke"]},"cancelled":false,"outcomes":{"build":"success","publish":"success"},"outputs":{},"step_outcomes":{"build":["success","success","success","success","success","success"],"publish":["success"]},"step_outputs":{}}]}
JSON
run 0 separate-publish
cp "$r/.github/workflows/release.yml" "$w/separate-workflow";cp "$w/contexts" "$w/separate-contexts"
awk '/^  publish:/ {publisher=1} publisher && /    if: inputs.publish/ {print "    if: always() && inputs.publish";next} {print}' "$w/separate-workflow" > "$r/.github/workflows/release.yml"
for outcome in failure cancelled;do
 sed "s/\"build\":\"success\"/\"build\":\"$outcome\"/" "$w/separate-contexts" > "$w/contexts"
 run 1 "publication-outlives-$outcome-after-successful-steps"
done
cp "$w/separate-workflow" "$r/.github/workflows/release.yml";cp "$w/separate-contexts" "$w/contexts"
sed '/needs: build/d' "$r/.github/workflows/release.yml" > "$w/no-edge";cp "$w/no-edge" "$r/.github/workflows/release.yml"
run 1 missing-proof-edge
awk -F '\t' '$1=="verdict" && $2=="publish-required-proof" && $5=="fail" {ok=1} END {exit !ok}' "$w/missing-proof-edge.results"
separate_publish=no
cp "$w/original-contexts" "$w/contexts"
sed 's/^  group:.*/  group: shared/' "$w/original" > "$r/.github/workflows/release.yml"
run 1 shared-concurrency
awk -F '\t' '$1=="verdict" && $2=="release-concurrency" && $5=="fail" {ok=1} END {exit !ok}' "$w/shared-concurrency.results"
sed 's/^  cancel-in-progress:.*/  cancel-in-progress: true/' "$w/original" > "$r/.github/workflows/release.yml"
run 1 cancellable-publish
awk -F '\t' '$1=="verdict" && $2=="release-concurrency" && $5=="fail" {ok=1} END {exit !ok}' "$w/cancellable-publish.results"
cat > "$w/group" <<'YAML'
  group: ${{ format('release-{0}', github.event_name == 'pull_request' && github.ref || github.run_id) }}
YAML
awk 'FILENAME==ARGV[1] {replacement=$0;next} /^  group:/ {print replacement;next} {print}' "$w/group" "$w/original" > "$r/.github/workflows/release.yml"
run 0 formatted-concurrency
cat > "$w/group" <<'YAML'
  group: ${{ format('shared', github.run_id) }}
YAML
awk 'FILENAME==ARGV[1] {replacement=$0;next} /^  group:/ {print replacement;next} {print}' "$w/group" "$w/original" > "$r/.github/workflows/release.yml"
run 1 unused-identity
cat > "$w/group" <<'YAML'
  group: ${{ github.run_id == '7' && format('release-{0}', github.run_id) || 'shared' }}
YAML
awk 'FILENAME==ARGV[1] {replacement=$0;next} /^  group:/ {print replacement;next} {print}' "$w/group" "$w/original" > "$r/.github/workflows/release.yml"
run 2 identity-dependent-comparison
[ ! -e "$w/identity-dependent-comparison.results" ] || { echo 'FAIL: unsupported identity flow published partial policy evidence';exit 1; }
printf 'PASS: policy-workflow-contracts\n'
