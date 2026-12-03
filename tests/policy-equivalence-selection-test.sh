#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/equivalence-observation.sh -- a valid distribution containing only roles owned by other proof adapters cannot stand in for a completed build comparison.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/equivalence-selection.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
printf 'data\tdata\tSHASUMS\t-\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="package" {$3="false"} {print}' "$w/context" > "$w/no-package"
mkdir "$w/dist";printf 'fixture data\n' > "$w/dist/SHASUMS"
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/no-package" --out "$w/plan"
sh "$here/scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/conformance" > "$w/out" 2> "$w/error" || { cat "$w/error";echo 'FAIL: valid data-only conformance fixture';exit 1; }
rc=0
sh "$here/scripts/policy/equivalence-observation.sh" produce --root "$r" --plan "$w/plan" --left "$w/dist" --right "$w/dist" --left-evidence "$w/conformance" --right-evidence "$w/conformance" --evidence "$w/equivalence" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/equivalence" ] && grep -q 'no source-planned comparable artifact roles' "$w/error" || { echo "FAIL: non-comparison roles returned $rc or produced comparison evidence";cat "$w/error";exit 1; }
rc=0
sh "$here/scripts/policy/compatibility-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --artifact-evidence "$w/conformance" --evidence "$w/compatibility" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/compatibility" ] || { echo 'FAIL: zero program observations became complete compatibility';cat "$w/error";exit 1; }
printf 'PASS: policy-equivalence-selection\n'
