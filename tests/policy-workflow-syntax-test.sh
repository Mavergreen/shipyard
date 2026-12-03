#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh -- every tracked or candidate workflow is parsed by the same strict native reader; unsupported syntax cannot become a successful check.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-syntax.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
run() {
 want=$1;name=$2;verdict=$3
 rc=0;sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/err" "$w/out";exit 1; }
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="workflow-duplicate-keys" && $3==want {found=1} END{exit !found}' "$w/out" || { echo "FAIL: $name missing workflow syntax verdict $verdict";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/out"
}
run 0 no-workflows not-applicable
printf 'on: {push: {branches: [main]}}\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps: [{run: echo test}]\n' > "$r/.github/workflows/CI.yml"
git -C "$r" add .github
run 0 tracked-valid pass
cp "$r/.github/workflows/CI.yml" "$w/valid"
printf 'on: {push: {branches: [main]}}\non: pull_request\njobs: {}\n' > "$r/.github/workflows/CI.yml"
run 2 duplicate-top-level blocked
printf 'on: {push: {branches: [main]}}\njobs:\n  build:\n    env: {KEY: one, KEY: two}\n' > "$r/.github/workflows/CI.yml"
run 2 duplicate-flow-key blocked
cp "$w/valid" "$r/.github/workflows/CI.yml"
printf 'on: {push: {branches: [main]}}\njobs:\n  build:\n    steps:\n      - run: |\n          on: first\n          on: second\n' > "$r/.github/workflows/candidate.yaml"
run 0 candidate-block-scalar pass
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/candidate.snapshot"
rc=0;sh "$here/scripts/policy/freeze-input.sh" "$r" "$w/candidate.snapshot" .github/workflows/candidate.yaml "$w/candidate-default" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/candidate-default" ] || { echo 'FAIL: untracked metadata became trusted by default';exit 1; }
sh "$here/scripts/policy/freeze-input.sh" "$r" "$w/candidate.snapshot" .github/workflows/candidate.yaml "$w/candidate-explicit" --allow-candidate
printf 'on: {push: {branches: [main]}}\njobs: {}\njobs: {}\n' > "$r/.github/workflows/candidate.yaml"
run 2 candidate-duplicate blocked
rm "$r/.github/workflows/candidate.yaml"
printf 'on: &events [push]\njobs: {}\n' > "$r/.github/workflows/CI.yml"
run 2 unsupported-anchor blocked
cp "$w/valid" "$r/.github/workflows/CI.yml"
printf 'on: {push: {branches: [main]}}\non: pull_request\n' > "$r/not-a-workflow.txt"
run 0 nonworkflow-ignored pass
cp "$w/valid" "$r/.github/workflows/candidate %25.yaml"
run 0 encoded-candidate-path pass
rm "$r/.github/workflows/candidate %25.yaml"
ln -s ../CI.yml "$r/.github/workflows/linked.yml"
run 2 linked-workflow blocked
rm "$r/.github/workflows/linked.yml"
mkdir "$w/bin"
printf '#!/bin/sh\nexit 99\n' > "$w/bin/python3";chmod +x "$w/bin/python3"
PATH="$w/bin:$PATH";export PATH
run 0 native-reader-only pass
printf 'PASS: policy-workflow-syntax\n'
