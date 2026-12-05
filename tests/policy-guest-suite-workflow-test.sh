#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/test-discovery.sh -- the typed guest step runs the same installed shared suite copied into the workspace.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-guest-suite.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat > "$w/direct.yml" <<'YAML'
on: workflow_dispatch
jobs:
  verify:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: cp -R "$SHIPYARD_SCRIPTS" .shipyard-scripts
      - uses: Mavergreen/mavericks-vm@v1
        with:
          run: |
            set -eu
            sw_vers
            SHIPYARD_SCRIPTS="$PWD/.shipyard-scripts" sh .shipyard-scripts/run-repo-tests.sh
YAML
run() {
 name=$1;code=$2;want=$3;rc=0
 sh "$here/scripts/policy/workflow/model.sh" test-discovery --guest --workflow "$w/$name.yml" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$code" ] || { echo "FAIL: $name exit $rc expected $code";cat "$w/report" "$w/error";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v want="$want" '$1=="result" && $2=="target-suites" {n++;if($3==want)found++} END{exit (n!=1 || found!=1)}' "$w/report" ||
  { echo "FAIL: $name expected $want";cat "$w/report";exit 1; }
}
run direct 0 pass
sed '/      - run: cp -R/d' "$w/direct.yml" > "$w/no-copy.yml"
run no-copy 1 fail
sed 's|cp -R "\$SHIPYARD_SCRIPTS"|cp -R examples|' "$w/direct.yml" > "$w/wrong-copy.yml"
run wrong-copy 1 fail
awk '{print} /- run: cp -R/ {print "        env:\n          SHIPYARD_SCRIPTS: examples"}' "$w/direct.yml" > "$w/shadowed-copy.yml"
run shadowed-copy 1 fail
sed 's|sh .shipyard-scripts/run-repo-tests.sh|sh .shipyard-scripts/run-repo-tests.sh \|\| true|' "$w/direct.yml" > "$w/masked.yml"
run masked 2 blocked
awk '{if($0~/SHIPYARD_SCRIPTS=.*run-repo-tests/)print "            exit 0";print}' "$w/direct.yml" > "$w/early-success.yml"
run early-success 2 blocked
sed 's|sh .shipyard-scripts/run-repo-tests.sh|sh tests/smoke.sh|' "$w/direct.yml" > "$w/smoke-only.yml"
run smoke-only 1 fail
sed 's|Mavergreen/mavericks-vm@v1|example/unrelated@v1|' "$w/direct.yml" > "$w/no-vm.yml"
run no-vm 0 not-applicable
printf 'PASS: policy-guest-suite-workflow\n'
