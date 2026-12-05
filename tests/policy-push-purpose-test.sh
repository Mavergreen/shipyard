#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/push-purpose.md -- a scoped request identifies the intended CI workflow for the exact push or empty probe.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/push-purpose-test.XXXXXX");trap 'rm -rf "$w"' EXIT
# spec: scripts/policy/registry.tsv -- publish the source-bound push intent check scope.
sh "$here/scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="push-purpose" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry" || {
 echo 'FAIL: push-purpose is absent from implemented policy coverage'
 exit 1
}
policy_fixture "$w/product";r=$w/product
git -C "$r" remote add origin https://github.com/Mavergreen/widget
commit() { git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm "$@"; }
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
name: CI
on:
  push:
    branches: [main, review]
    paths: [src/**]
jobs:
  build:
    runs-on: ubuntu-latest
    steps: [{run: build}]
YAML
cat > "$r/.github/workflows/probe.yml" <<'YAML'
name: Discovery
on:
  push:
    branches: [probe/**]
jobs:
  sample:
    runs-on: ubuntu-latest
    steps: [{run: sample}]
YAML
git -C "$r" add -- .github;commit baseline
base=$(git -C "$r" rev-parse HEAD)
mkdir "$r/src";printf 'real change\n' > "$r/src/main";git -C "$r" add -- src;commit changed-source
printf 'another change\n' > "$r/src/next";git -C "$r" add -- src;commit changed-related-source
make_input() {
 name=$1;ref=$2;kind=$3;path=$4;cleanup=$5;revision=$(git -C "$r" rev-parse HEAD)
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.source"
 shasum -a 256 < "$w/$name.source" > "$w/hash";read -r snapshot rest < "$w/hash"
 {
  printf 'schema\tshipyard-lifecycle-proposal/v1\nidentity\toperation\tpush\nidentity\trepository\tMavergreen/widget\nidentity\trepository-id\t42\nidentity\tref\t%s\n' "$ref"
  printf 'identity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\tmutation-scope\tgit-push\nend\t8\n' "$base" "$revision" "$snapshot"
 } > "$w/$name.proposal"
 {
  printf 'schema\tshipyard-lifecycle-observation/v1\nidentity\trepository\tMavergreen/widget\nidentity\trepository-id\t42\nidentity\tref\t%s\nidentity\trevision\t%s\nidentity\tsampled-at\t%s\n' "$ref" "$base" "$(date +%s)"
  printf 'coverage\tpulls\tcomplete\ncoverage\tissues\tcomplete\ncoverage\truns\tcomplete\nend\t8\n'
 } > "$w/$name.observed"
 {
  printf 'schema\tshipyard-push-purpose/v1\nidentity\trepository\tMavergreen/widget\nidentity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tref\t%s\n' "$base" "$revision" "$ref"
  printf 'identity\tkind\t%s\nidentity\tworkflow\t%s\nidentity\tcleanup-ref\t%s\nidentity\tpurpose\tMeasure the hosted source-build behavior for this request\nend\t8\n' "$kind" "$path" "$cleanup"
 } > "$w/$name.purpose"
}
run() {
 name=$1;want=$2;verdict=$3;shift 3
 rc=0
 sh "$here/scripts/lifecycle-preflight.sh" --operation push --root "$r" --observed "$w/$name.observed" --proposal "$w/$name.proposal" --out "$w/$name.report" "$@" || rc=$?
 [ "$rc" = "$want" ] && [ -f "$w/$name.report" ] || { echo "FAIL: $name returned $rc or omitted the report";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v verdict="$verdict" '
  $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
  $1=="result" && $2=="push-purpose" {n++;if($3==verdict)matched++}
  END{exit !(authority==1 && (verdict=="absent"?!n:(n==1 && matched==1)))}' "$w/$name.report" || { echo "FAIL: $name has wrong push intent evidence";cat "$w/$name.report";exit 1; }
}
make_input existing refs/heads/review source-change .github/workflows/ci.yml -
run existing 0 absent
make_input combined refs/heads/review source-change .github/workflows/ci.yml -
run combined 0 pass --push-purpose "$w/combined.purpose"
make_input wrong-workflow refs/heads/other source-change .github/workflows/ci.yml -
run wrong-workflow 2 blocked --push-purpose "$w/wrong-workflow.purpose"
make_input unrelated-commit refs/heads/review source-change .github/workflows/ci.yml -
awk -F '\t' 'BEGIN{OFS="\t"} $2=="revision" {$3="0000000000000000000000000000000000000000"} {print}' "$w/unrelated-commit.purpose" > "$w/changed-purpose"
mv "$w/changed-purpose" "$w/unrelated-commit.purpose"
run unrelated-commit 2 blocked --push-purpose "$w/unrelated-commit.purpose"
base=$(git -C "$r" rev-parse HEAD);commit probe --allow-empty
make_input probe refs/heads/probe/runner empty-probe .github/workflows/probe.yml refs/heads/probe/runner
run probe 0 pass --push-purpose "$w/probe.purpose"
awk -F '\t' '
 $1=="result" && $2=="push-purpose" && $4==".github/workflows/probe.yml" && index($5,"empty probe") &&
 index($6,"refs/heads/probe/runner") {n++}
 END{exit n!=1}' "$w/probe.report"
make_input wrong-cleanup refs/heads/probe/runner empty-probe .github/workflows/probe.yml refs/heads/main
run wrong-cleanup 2 blocked --push-purpose "$w/wrong-cleanup.purpose"
make_input main-probe refs/heads/main empty-probe .github/workflows/ci.yml refs/heads/main
run main-probe 2 blocked --push-purpose "$w/main-probe.purpose"
make_input disguised-probe refs/heads/probe/runner source-change .github/workflows/probe.yml -
run disguised-probe 2 blocked --push-purpose "$w/disguised-probe.purpose"
printf '%s\n' 'PASS: policy-push-purpose'
