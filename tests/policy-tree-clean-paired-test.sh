#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- pair the source-tree assertion around reviewed builds in the same Git checkout and selected job instance.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/tree-clean-paired.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows" "$r/scripts"
cp "$here/scripts/assert-tree-clean.sh" "$r/scripts/"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: push
jobs:
  call:
    uses: ./.github/workflows/lib.yml
YAML
cat > "$w/library" <<'YAML'
on: workflow_call
jobs:
  work:
    runs-on: ubuntu-latest
    defaults:
      run:
        working-directory: source
    steps:
      - uses: actions/checkout@v7
        with:
          path: source
      - run: sh scripts/assert-tree-clean.sh --record
      - run: ./assemble
      - run: sh scripts/assert-tree-clean.sh
YAML
cp "$w/library" "$r/.github/workflows/lib.yml"
printf 'Review: assemble builds the checked-out source from its configured working directory.\n' > "$r/review.txt"
review() {
 sha=$(shasum -a 256 < "$r/.github/workflows/lib.yml" | cut -c1-64)
 {
  printf 'schema\tshipyard-workflow-contracts/v1\nidentity\tsource-path\t.github/workflows/lib.yml\nidentity\tsource-sha256\t%s\n' "$sha"
  i=0;for role in ${reviewed_roles:-source auxiliary build auxiliary};do
   printf 'operation\t%s\t%s\t%s\treviewed-product\n' "${reviewed_job:-work}" "$i" "$role"
   i=$((i+1))
  done
  printf 'end\t%s\n' "$((i+2))"
 } > "$r/lib.contracts.tsv"
 sha=$(shasum -a 256 < "$r/lib.contracts.tsv" | cut -c1-64)
 printf 'lib.contracts.tsv\t%s\tproduct-specific\tclassifies fixture roles\treview.txt\twhen the workflow changes\t-\t-\n' "$sha" > "$r/compatibility-decisions.tsv"
 printf '{".github/workflows/lib.yml":"lib.contracts.tsv"}\n' > "$r/graph-contracts.json"
 git -C "$r" add .
}
cat > "$w/context.original" <<'JSON'
{"cases":[
 {"name":"feedback","context":{"github":{"event_name":"push"}},"cancelled":false,"outcomes":{"root/call":"success","root/call/work":"success"},"step_outcomes":{"root/call/work":["success","success","success","success"]},"step_outputs":{}}
]}
JSON
cp "$w/context.original" "$w/context"
run() {
 want=$1;name=$2;review
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name.closure"
 rc=0;sh "$here/scripts/policy/workflow/model.sh" graph --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --contexts "$w/context" --scope tree-clean-paired --contracts graph-contracts.json --out "$w/$name.report" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/err";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else
  verdict=pass;[ "$want" = 0 ] || verdict=fail
  subject=root/call/${reviewed_job:-work}/${reviewed_step:-2}
  awk -F '\t' -v verdict="$verdict" -v subject="$subject" '
   $1=="verdict" && $2=="tree-clean-paired" && $3=="feedback" && $4==subject && $5==verdict {n++}
   END{exit n!=1}
  ' "$w/$name.report"
 fi
}
run 0 reachable-pair
sed 's/run: sh scripts\/assert-tree-clean.sh --record/run: echo scripts\/assert-tree-clean.sh --record/' "$w/library" > "$r/.github/workflows/lib.yml"
run 1 mention-only
awk '{print} /--record$/ {print "        if: false"}' "$w/library" > "$r/.github/workflows/lib.yml"
run 1 baseline-unreachable
awk '{print} /run: sh scripts\/assert-tree-clean.sh$/ {print "        if: false"}' "$w/library" > "$r/.github/workflows/lib.yml"
run 1 after-unreachable
awk '{print} /run: sh scripts\/assert-tree-clean.sh$/ {print "        continue-on-error: true"}' "$w/library" > "$r/.github/workflows/lib.yml"
run 1 tolerated-after
awk '{print} /run: sh scripts\/assert-tree-clean.sh$/ {print "        working-directory: other"}' "$w/library" > "$r/.github/workflows/lib.yml"
run 1 after-other-checkout
awk '{print} /run: sh scripts\/assert-tree-clean.sh$/ {print "        working-directory: /"}' "$w/library" > "$r/.github/workflows/lib.yml"
run 2 absolute-root
awk '{print} /run: sh scripts\/assert-tree-clean.sh$/ {print "        env: {GIT_DIR: other}"}' "$w/library" > "$r/.github/workflows/lib.yml"
run 2 changed-git-dir
sed '/run: sh scripts\/assert-tree-clean.sh$/s/$/ --record/' "$w/library" > "$r/.github/workflows/lib.yml"
run 1 baseline-reset
cp "$w/library" "$r/.github/workflows/lib.yml"
sed 's/"success","success","success","success"/"success","success","skipped","success"/' "$w/context.original" > "$w/context"
run 2 missing-build-scenario
cp "$w/context.original" "$w/context"
printf 'echo wrong helper\n' > "$r/scripts/assert-tree-clean.sh"
run 2 unverified-helper
cp "$here/scripts/assert-tree-clean.sh" "$r/scripts/"
awk '
 /--record$/ {print "      - uses: Mavergreen/shipyard/.github/actions/install@v1"}
 {gsub(/scripts\/assert-tree-clean.sh/, "\042$SHIPYARD_SCRIPTS/assert-tree-clean.sh\042");print}
' "$w/library" > "$r/.github/workflows/lib.yml"
reviewed_roles='source auxiliary auxiliary build auxiliary'
reviewed_step=3
sed 's/\["success","success","success","success"\]/["success","success","success","success","success"]/' "$w/context.original" > "$w/context"
run 0 selected-installed-helper
awk '{print} /actions\/install@v1$/ {print "        if: false"}' "$r/.github/workflows/lib.yml" > "$w/skipped-provider"
cp "$w/skipped-provider" "$r/.github/workflows/lib.yml"
run 2 skipped-installed-helper
# spec: .github/workflows/linux-host.yml -- the production host suites are a
#       build-bearing workflow so the assertion surrounds real test operations.
cp "$here/.github/workflows/linux-host.yml" "$r/.github/workflows/lib.yml"
reviewed_job=strict-host
reviewed_roles='source auxiliary auxiliary auxiliary auxiliary build auxiliary auxiliary auxiliary auxiliary'
reviewed_step=5
sed -e 's@root/call/work@root/call/strict-host@g' -e 's/\["success","success","success","success"\]/["success","success","success","success","success","success","success","success","success","success"]/' "$w/context.original" > "$w/context"
run 0 production-host-suites
printf 'PASS: policy-tree-clean-paired\n'
