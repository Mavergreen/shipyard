#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- publishing scenarios must reach the publisher with a fresh source-bound build.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-publish-rebuilds.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
cat > "$w/workflow" <<'YAML'
on: [push, pull_request]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: build
  publish:
    needs: build
    if: github.event_name == 'push'
    runs-on: ubuntu-latest
    steps:
      - run: publish
YAML
cp "$w/workflow" "$r/.github/workflows/release.yml"
printf 'These fixture steps stand for the build and publishing operations.\n' > "$r/review.txt"
printf '{".github/workflows/release.yml":"release.contracts.tsv"}\n' > "$r/graph-contracts.json"
write_contract() {
 sha=$(shasum -a 256 < "$r/.github/workflows/release.yml" | cut -c1-64)
 {
  printf 'schema\tshipyard-workflow-contracts/v1\nidentity\tsource-path\t.github/workflows/release.yml\nidentity\tsource-sha256\t%s\n' "$sha"
  printf 'operation\tbuild\t0\tbuild\treviewed-product\noperation\tpublish\t0\tpublish\treviewed-product\nend\t4\n'
 } > "$r/release.contracts.tsv"
 sha=$(shasum -a 256 < "$r/release.contracts.tsv" | cut -c1-64)
 printf 'release.contracts.tsv\t%s\tproduct-specific\tclassifies fixture roles\treview.txt\twhen workflow changes\t-\t-\n' "$sha" > "$r/compatibility-decisions.tsv"
 git -C "$r" add -A
}
cat > "$w/healthy" <<'JSON'
{"cases":[
 {"name":"main","context":{"github":{"event_name":"push","ref":"refs/heads/main"}},"policy":{"publish":true,"reuse":false},"cancelled":false,"outcomes":{"root/build":"success","root/publish":"success"},"step_outcomes":{"root/build":["success"],"root/publish":["success"]},"step_outputs":{}},
 {"name":"pr","context":{"github":{"event_name":"pull_request","ref":"refs/pull/2/merge"}},"policy":{"publish":false,"reuse":false},"cancelled":false,"outcomes":{"root/build":"success","root/publish":"success"},"step_outcomes":{"root/build":["success"],"root/publish":["success"]},"step_outputs":{}}
]}
JSON
cp "$w/healthy" "$w/contexts"
run() {
 want=$1;case_name=$2
 write_contract
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$case_name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" closure --root "$r" --snapshot "$w/$case_name.snapshot" --entry .github/workflows/release.yml --out "$w/$case_name.closure"
 rc=0
 sh "$here/scripts/policy/workflow/model.sh" graph --root "$r" --snapshot "$w/$case_name.snapshot" --entry .github/workflows/release.yml --closure "$w/$case_name.closure" --contexts "$w/contexts" --scope publish-rebuilds --contracts graph-contracts.json --out "$w/$case_name.report" > "$w/out" 2> "$w/err" || rc=$?
 if [ "$rc" != "$want" ];then cat "$w/err";echo "FAIL: $case_name got $rc expected $want";exit 1;fi
 if [ "$want" = 2 ];then [ ! -e "$w/$case_name.report" ];else grep -q '^end' "$w/$case_name.report";fi
}
verdict() {
 awk -F '\t' -v want="$2" '$1=="verdict" && $2=="publish-rebuilds" && $3=="main" && $4=="root/publish/0" && $5==want {n++} END{exit n!=1}' "$w/$1.report"
}
run 0 fresh
verdict fresh pass
sed '/"name":"main"/s/"reuse":false/"reuse":true/' "$w/healthy" > "$w/contexts"
run 1 earlier-green
verdict earlier-green fail
cp "$w/healthy" "$w/contexts"
sed '/    needs: build/d' "$w/workflow" > "$r/.github/workflows/release.yml"
run 1 missing-fresh-build-edge
verdict missing-fresh-build-edge fail
cp "$w/workflow" "$r/.github/workflows/release.yml"
sed '/"name":"main"/d' "$w/healthy" > "$w/contexts"
run 2 missing-publishing-case
printf 'PASS: policy-publish-rebuilds\n'
