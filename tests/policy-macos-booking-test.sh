#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/macos-runner-booking.md -- derive the exact booking request from applicable tracked source and caller-supplied minutes.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/macos-booking-test.XXXXXX");trap 'rm -rf "$w"' EXIT
# spec: scripts/policy/registry.tsv -- publish the exact hosted runner booking request scope.
sh "$here/scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="macos-runner-booking" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry" || {
 echo 'FAIL: macos-runner-booking is absent from implemented policy coverage'
 exit 1
}
policy_fixture "$w/product";r=$w/product
git -C "$r" remote add origin https://github.com/Mavergreen/widget
commit() { git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm "$1"; }
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
name: CI
on:
  push:
    branches: [review]
    paths: [src/**]
jobs:
  linux-guest:
    runs-on: ubuntu-latest
    steps: [{run: 'obsolete guest on Linux'}]
  macs:
    needs: linux-guest
    uses: ./.github/workflows/mac-tests.yml
YAML
cat > "$r/.github/workflows/mac-tests.yml" <<'YAML'
name: Modern smoke
on: workflow_call
jobs:
  native:
    runs-on: macos-26
    steps: [{run: smoke}]
  other:
    runs-on: macos-15-intel
    if: github.ref == 'refs/heads/review'
    steps: [{run: smoke}]
  retired:
    runs-on: macos-14
    if: false
    steps: [{run: smoke}]
YAML
cp "$r/.github/workflows/mac-tests.yml" "$w/mac-tests.yml"
cat > "$r/.github/workflows/excluded.yml" <<'YAML'
name: Other
on:
  push:
    branches: [other]
jobs:
  remote:
    uses: unknown/workflows/.github/workflows/unknown.yml@v1
YAML
git -C "$r" add -- .github;commit baseline
base=$(git -C "$r" rev-parse HEAD)
printf 'unrelated\n' > "$r/README.md";git -C "$r" add -- README.md;commit docs
printf 'schema\tshipyard-macos-booking-minutes/v1\nend\t0\n' > "$w/no-minutes"
{
 printf 'schema\tshipyard-macos-booking-minutes/v1\n'
 printf 'job\t.github/workflows/ci.yml#root/macs/native\tmacos-26\t12\n'
 printf 'job\t.github/workflows/ci.yml#root/macs/other\tmacos-15-intel\t18\nend\t2\n'
} > "$w/minutes"
make_input() {
 revision=$1;ref=$2;name=$3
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
}
run() {
 name=$1;ref=$2;want=$3;verdict=$4;jobs=$5;shift 5
 make_input "$(git -C "$r" rev-parse HEAD)" "$ref" "$name"
 rc=0
 sh "$here/scripts/lifecycle-preflight.sh" --operation push --root "$r" --observed "$w/$name.observed" --proposal "$w/$name.proposal" --out "$w/$name.report" "$@" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc, expected $want"; [ ! -f "$w/$name.report" ] || cat "$w/$name.report";exit 1; }
 [ -f "$w/$name.report" ] || { echo "FAIL: $name produced no booking proposal";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v verdict="$verdict" -v count="$jobs" '
  $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
  $1=="result" && $2=="macos-runner-booking" {n++;if($3==verdict)matched++}
  $1=="result" && $2=="macos-runner-booking-job" && $3=="pass" {jobs++}
  END{exit !(authority==1 && jobs==count && (verdict=="absent"?!n:(n==1 && matched==1)))}' "$w/$name.report" || { echo "FAIL: $name has wrong request evidence";cat "$w/$name.report";exit 1; }
}
run existing-interface refs/heads/review 0 absent 0
run paths-exclude-mac refs/heads/review 0 not-applicable 0 --macos-booking "$w/no-minutes"
mkdir "$r/src";printf 'real change\n' > "$r/src/main";git -C "$r" add -- src;commit changed-source
run complete-request refs/heads/review 2 blocked 2 --macos-booking "$w/minutes"
awk -F '\t' '
 $1=="result" && $2=="macos-runner-booking-job" && $4==".github/workflows/ci.yml#root/macs/native" && $5=="macos-26, expected 12 minutes" {a++}
 $1=="result" && $2=="macos-runner-booking-job" && $4==".github/workflows/ci.yml#root/macs/other" && $5=="macos-15-intel, expected 18 minutes" {b++}
 $1=="result" && $2=="macos-runner-booking" && index($5,"coordinator") {c++}
 END{exit !(a==1 && b==1 && c==1)}' "$w/complete-request.report"
run missing-estimates refs/heads/review 2 blocked 0 --macos-booking "$w/no-minutes"
run unresolved-remote refs/heads/other 2 blocked 0 --macos-booking "$w/no-minutes"
run excluded-workflows refs/heads/else 0 not-applicable 0 --macos-booking "$w/no-minutes"
sed 's/macos-26/macos-15/g' "$w/minutes" > "$w/wrong-label"
run wrong-runner refs/heads/review 2 blocked 0 --macos-booking "$w/wrong-label"
sed 's/runs-on: macos-26/runs-on: ${{ vars.UNKNOWN }}/' "$w/mac-tests.yml" > "$r/.github/workflows/mac-tests.yml"
git -C "$r" add -- .github;commit dynamic-runner
run unresolved-runner refs/heads/review 2 blocked 0 --macos-booking "$w/minutes"
printf '%s\n' 'PASS: policy-macos-booking'
