#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/pr-explicit.md -- show the exact PR-only required check and rationale and leave the proposed operation blocked for agreement.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/pr-approval-request-test.XXXXXX");trap 'rm -rf "$w"' EXIT
# spec: scripts/policy/registry.tsv -- publish the exact PR-only protected check request scope.
sh "$here/scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="pr-explicit" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry" || {
 echo 'FAIL: pr-explicit is absent from implemented policy coverage'
 exit 1
}
policy_fixture "$w/product";r=$w/product
git -C "$r" remote add origin https://github.com/Mavergreen/widget
commit() { git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm "$1"; }
mkdir -p "$r/.github/workflows" "$w/evidence"
path=.github/workflows/ci.yml
cat > "$r/$path" <<'YAML'
name: PR CI
on:
  pull_request:
    branches: [main]
    paths: [src/**]
jobs:
  build:
    runs-on: ubuntu-latest
    steps: [{run: build}]
  required:
    name: required (ci)
    needs: [build]
    if: always()
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/shipyard/.github/actions/required-gate@v1
        with:
          needs: ${{ toJSON(needs) }}
YAML
cp "$r/$path" "$w/ci.yml"
git -C "$r" add -- .github;commit baseline
base=$(git -C "$r" rev-parse HEAD)
mkdir "$r/src";printf 'real change\n' > "$r/src/main";git -C "$r" add -- src;commit changed-source
cat > "$w/evidence/checks.json" <<'JSON'
{"schema":"github-required-check-metadata/v1","repository_id":42,"branch":"main","legacy":{"strict":true,"contexts":["required (ci)"],"checks":[{"context":"required (ci)","app_id":15368}]},"rules":[]}
JSON
cp "$w/evidence/checks.json" "$w/checks.json"
make_input() {
 name=$1;revision=$(git -C "$r" rev-parse HEAD)
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.source"
 shasum -a 256 < "$w/$name.source" > "$w/hash";read -r snapshot rest < "$w/hash"
 epoch=$(date +%s)
 {
  printf 'schema\tshipyard-lifecycle-proposal/v1\nidentity\toperation\treview\nidentity\trepository\tMavergreen/widget\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\n'
  printf 'identity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\tmutation-scope\treview-record\nend\t8\n' "$base" "$revision" "$snapshot"
 } > "$w/$name.proposal"
 {
  printf 'schema\tshipyard-lifecycle-observation/v1\nidentity\trepository\tMavergreen/widget\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\nidentity\trevision\t%s\nidentity\tsampled-at\t%s\n' "$base" "$epoch"
  printf 'coverage\tpulls\tcomplete\ncoverage\tissues\tcomplete\ncoverage\truns\tcomplete\nend\t8\n'
 } > "$w/$name.observed"
 {
  printf 'schema\tshipyard-pr-approval-intent/v1\nidentity\trepository\tMavergreen/widget\nidentity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsampled-at\t%s\n' "$base" "$revision" "$epoch"
  printf 'identity\thead-ref\trefs/heads/review-widget\nidentity\tworkflow\t%s\nidentity\treason\tRequest the protected PR-only CI verdict before the change reaches main\nend\t7\n' "$path"
 } > "$w/evidence/intent.tsv"
}
run() {
 name=$1;want=$2;checks=$3;shift 3
 rc=0
 sh "$here/scripts/lifecycle-preflight.sh" --operation review --root "$r" --observed "$w/$name.observed" --proposal "$w/$name.proposal" --out "$w/$name.report" "$@" || rc=$?
 [ "$rc" = 2 ] && [ -f "$w/$name.report" ] || { echo "FAIL: $name returned $rc or omitted the report";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v verdict="$want" -v count="$checks" '
  $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
  $1=="result" && $2=="pr-explicit" {n++;if($3==verdict)matched++}
  $1=="result" && $2=="pr-explicit-check" && $3=="pass" {checks++}
  END{exit !(authority==1 && checks==count && (verdict=="absent"?!n:(n==1 && matched==1)))}' "$w/$name.report" || { echo "FAIL: $name has wrong PR request evidence";cat "$w/$name.report";exit 1; }
}
make_input unchanged-review
run unchanged-review absent 0
make_input exact-request
run exact-request blocked 1 --pr-review "$w/evidence"
awk -F '\t' '
 $1=="result" && $2=="pr-explicit-check" && $4==".github/workflows/ci.yml#required" && index($5,"required (ci)") {a++}
 $1=="result" && $2=="pr-explicit" && $4=="refs/heads/review-widget" && index($5,"before the change reaches main") && index($6,"maintainer") {b++}
 END{exit !(a==1 && b==1)}' "$w/exact-request.report"
make_input unknown-protection
sed 's/"repository_id":42/"repository_id":43/' "$w/checks.json" > "$w/evidence/checks.json"
run unknown-protection blocked 0 --pr-review "$w/evidence"
make_input absent-required-context
sed 's/required (ci)/another-check/g' "$w/checks.json" > "$w/evidence/checks.json"
run absent-required-context blocked 0 --pr-review "$w/evidence"
make_input wrong-check-app
sed 's/"app_id":15368/"app_id":9999/' "$w/checks.json" > "$w/evidence/checks.json"
run wrong-check-app blocked 0 --pr-review "$w/evidence"
make_input ruleset-check
cat > "$w/evidence/checks.json" <<'JSON'
{"schema":"github-required-check-metadata/v1","repository_id":42,"branch":"main","legacy":{"strict":false,"contexts":[],"checks":[]},"rules":[{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"required (ci)","integration_id":15368}]}}]}
JSON
run ruleset-check blocked 1 --pr-review "$w/evidence"
cp "$w/checks.json" "$w/evidence/checks.json"
make_input missing-rationale
awk -F '\t' 'BEGIN{OFS="\t"} $2=="reason" {$3=""} {print}' "$w/evidence/intent.tsv" > "$w/intent"
mv "$w/intent" "$w/evidence/intent.tsv"
run missing-rationale blocked 0 --pr-review "$w/evidence"
awk '/^on:$/ {print;print "  push:";next} {print}' "$w/ci.yml" > "$r/$path"
git -C "$r" add -- "$path";commit push-also-produces-check
make_input not-pr-only
run not-pr-only blocked 0 --pr-review "$w/evidence"
cp "$w/ci.yml" "$r/$path"
cat > "$r/.github/workflows/push.yml" <<'YAML'
name: Same check elsewhere
on: push
jobs:
  counterfeit:
    name: required (ci)
    runs-on: ubuntu-latest
    steps: [{run: false}]
YAML
git -C "$r" add -- .github;commit duplicate-context
make_input duplicate-context
run duplicate-context blocked 0 --pr-review "$w/evidence"
printf '%s\n' 'PASS: policy-pr-approval-request'
