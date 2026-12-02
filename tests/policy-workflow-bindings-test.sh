#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/bindings.sh -- opaque product operations need complete source-bound reviewed classifications; a description is not execution proof.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-bindings.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
printf 'on: push\njobs:\n  build:\n    runs-on: ubuntu-latest\n    steps:\n      - run: build\n      - run: test\n' > "$r/.github/workflows/release.yml"
sha=$(shasum -a 256 < "$r/.github/workflows/release.yml" | cut -c1-64)
printf 'schema\tshipyard-workflow-contracts/v1\nidentity\tsource-path\t.github/workflows/release.yml\nidentity\tsource-sha256\t%s\noperation\tbuild\t0\tbuild\treviewed-product\noperation\tbuild\t1\tportable-proof\treviewed-product\nend\t4\n' "$sha" > "$r/workflow-contracts.tsv"
printf 'Review classifies both opaque commands. Actual execution evidence is separate.\n' > "$r/workflow-review.txt"
review() {
 digest=$(shasum -a 256 < "$r/${contract_name:-workflow-contracts.tsv}" | cut -c1-64)
 contract_ep=$(printf '%s' "${contract_name:-workflow-contracts.tsv}" | sh "$here/scripts/policy/format.sh" encode)
 printf '%s\t%s\tproduct-specific\tclassifies both opaque product operations\tworkflow-review.txt\twhen source or classifications change\t-\t-\n' "$contract_ep" "$digest" > "$r/compatibility-decisions.tsv"
 git -C "$r" add .
}
review
contract_name=workflow-contracts.tsv
S=$here/scripts/policy/workflow/bindings.sh
run() {
 want=$1;name=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" read "$r/.github/workflows/release.yml" --out "$w/$name.model"
 rc=0;sh "$S" --root "$r" --snapshot "$w/$name.snapshot" --model "$w/$name.model" --contracts "$contract_name" --out "$w/$name.bindings" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
}
run 0 complete
cp "$r/.github/workflows/release.yml" "$w/original-workflow"
cp "$r/workflow-contracts.tsv" "$w/original-contracts"
awk -F '\t' '$1=="classification" && $2=="build" && $3=="1" && $4=="portable-proof" && $5=="reviewed" {ok=1} END {exit !ok}' "$w/complete.bindings"
awk -F '\t' 'BEGIN {OFS="\t"} $1=="operation" && $4=="portable-proof" {next} $1=="end" {$2=3} {print}' "$r/workflow-contracts.tsv" > "$w/omitted";cp "$w/omitted" "$r/workflow-contracts.tsv"
review;run 2 omitted-operation
grep -q "unclassified operation" "$w/error" || { cat "$w/error";exit 1; }
sed 's/run: build/run: changed-build/' "$r/.github/workflows/release.yml" > "$w/changed";cp "$w/changed" "$r/.github/workflows/release.yml"
run 2 changed-workflow
reset_source() {
 cp "$w/original-workflow" "$r/.github/workflows/release.yml"
 cp "$w/original-contracts" "$r/workflow-contracts.tsv"
 review
}
rebind_source() {
 sha=$(shasum -a 256 < "$r/.github/workflows/release.yml" | cut -c1-64)
 awk -F '\t' -v sha="$sha" 'BEGIN {OFS="\t"} $1=="identity" && $2=="source-sha256" {$3=sha} {print}' "$r/workflow-contracts.tsv" > "$w/rebound"
 cp "$w/rebound" "$r/workflow-contracts.tsv";review
}
reset_source
sed 's/run: build/name: not-executable/' "$r/.github/workflows/release.yml" > "$w/nonexec";cp "$w/nonexec" "$r/.github/workflows/release.yml"
rebind_source;run 2 nonexecutable
grep -q 'run or uses' "$w/error" || { cat "$w/error";exit 1; }
reset_source
printf '  remote:\n    uses: Elsewhere/repo/.github/workflows/other.yml@v1\n' >> "$r/.github/workflows/release.yml"
rebind_source;run 2 unresolved-reusable
grep -q 'reusable' "$w/error" || { cat "$w/error";exit 1; }
reset_source
sed 's/portable-proof/artifact-proof/' "$r/workflow-contracts.tsv" > "$w/new-roles";cp "$w/new-roles" "$r/workflow-contracts.tsv"
run 2 stale-review
reset_source
contract_name='contract data%file.tsv'
git -C "$r" mv workflow-contracts.tsv "$contract_name"
review;run 0 encoded-contract-path
printf 'PASS: policy-workflow-bindings\n'
