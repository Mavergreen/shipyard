#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/same-tree-reuse.md -- exact version and green-build job bindings authorize skipping in the reviewed workflow closure.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-same-tree-caller.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
entry=.github/workflows/release.yml
cat > "$w/workflow" <<'YAML'
on: [push, pull_request]
jobs:
  version:
    runs-on: ubuntu-latest
    permissions: {contents: read, actions: read}
    outputs:
      reuse: ${{ steps.prior.outputs.reuse }}
    steps:
      - uses: actions/checkout@v7
        with: {persist-credentials: false}
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - id: ver
        run: echo "publish=no" >> "$GITHUB_OUTPUT"
      - id: prior
        uses: Mavergreen/shipyard/.github/actions/same-tree@v1
        with:
          publish: ${{ steps.ver.outputs.publish }}
          require-jobs: |
            build (x86_64)
            build (arm64)
            VM / execute
  build:
    name: build (${{ matrix.arch }})
    needs: version
    if: ${{ (github.ref == 'refs/heads/main' || github.event_name == 'pull_request') && needs.version.outputs.reuse == '' }}
    runs-on: ubuntu-latest
    strategy:
      matrix:
        arch: [x86_64, arm64]
    steps: [{run: build}]
  vm:
    name: VM
    needs: version
    if: needs.version.outputs.reuse == ''
    uses: ./.github/workflows/vm.yml
YAML
cp "$w/workflow" "$r/$entry"
cat > "$r/.github/workflows/vm.yml" <<'YAML'
on: workflow_call
jobs:
  execute:
    runs-on: ubuntu-latest
    steps: [{run: build}]
YAML
printf 'Review the real fixture operations and their workflow roles.\n' > "$r/review.txt"
printf '{".github/workflows/release.yml":"release.contracts.tsv",".github/workflows/vm.yml":"vm.contracts.tsv"}\n' > "$r/graph-contracts.json"
write_contracts() {
 sha=$(shasum -a 256 < "$r/$entry" | cut -c1-64)
 {
  printf 'schema\tshipyard-workflow-contracts/v1\nidentity\tsource-path\t%s\nidentity\tsource-sha256\t%s\n' "$entry" "$sha"
  printf 'operation\tversion\t0\tsource\treviewed-product\noperation\tversion\t1\tauxiliary\treviewed-product\n'
  printf 'operation\tversion\t2\tversion\treviewed-product\noperation\tversion\t3\treuse\treviewed-product\n'
  printf 'operation\tbuild\t0\tbuild\treviewed-product\nend\t7\n'
 } > "$r/release.contracts.tsv"
 sha=$(shasum -a 256 < "$r/.github/workflows/vm.yml" | cut -c1-64)
 {
  printf 'schema\tshipyard-workflow-contracts/v1\nidentity\tsource-path\t.github/workflows/vm.yml\nidentity\tsource-sha256\t%s\n' "$sha"
  printf 'operation\texecute\t0\tbuild\treviewed-product\nend\t3\n'
 } > "$r/vm.contracts.tsv"
 : > "$r/compatibility-decisions.tsv"
 for name in release vm;do
  sha=$(shasum -a 256 < "$r/$name.contracts.tsv" | cut -c1-64)
  printf '%s.contracts.tsv\t%s\tproduct-specific\tclassifies fixture roles\treview.txt\twhen workflow changes\t-\t-\n' "$name" "$sha" >> "$r/compatibility-decisions.tsv"
 done
 git -C "$r" add -A
}
run() {
 want=$1;test_name=$2
 write_contracts
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$test_name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" closure --root "$r" --snapshot "$w/$test_name.snapshot" --entry "$entry" --out "$w/$test_name.closure"
 rc=0
 sh "$here/scripts/policy/workflow/same-tree-caller.sh" --root "$r" --snapshot "$w/$test_name.snapshot" --entry "$entry" --closure "$w/$test_name.closure" --contracts graph-contracts.json --out "$w/$test_name.report" || rc=$?
 [ "$rc" = "$want" ] || { if [ -r "$w/$test_name.report" ];then cat "$w/$test_name.report";fi;echo "FAIL: $test_name returned $rc, expected $want";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$test_name.report"
}
run 0 actual-shape
sed '/build (arm64)/d' "$w/workflow" > "$r/$entry"
run 1 missing-matrix-job
sed 's/VM \/ execute/execute/' "$w/workflow" > "$r/$entry"
run 1 missing-reusable-caller-name
sed 's/steps.ver.outputs.publish/steps.other.outputs.publish/' "$w/workflow" > "$r/$entry"
run 1 wrong-publish-producer
sed 's/) \&\& needs.version/) || needs.version/' "$w/workflow" > "$r/$entry"
run 1 unguarded-build
sed 's/actions: read/actions: none/' "$w/workflow" > "$r/$entry"
run 1 unreadable-actions
printf 'PASS: policy-same-tree-caller\n'
