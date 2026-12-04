#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-evidence.sh -- a masked test shell crash is reported from the executed observation, while a checked child failure is allowed.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/test-crash-evidence.XXXXXX")
trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir "$r/tests" "$r/fixtures" "$w/dist"
cat > "$r/tests/crash.sh" <<'SUITE'
#!/bin/sh
# platform: host-agnostic
set -eu
trap 'exit 0' EXIT
: "$UNSET_OBSERVATION_VARIABLE"
SUITE
cat > "$r/fixtures/child.sh" <<'SUITE'
#!/bin/sh
set -eu
: "$UNSET_CHILD_VARIABLE"
SUITE
cat > "$r/tests/observed-child.sh" <<'SUITE'
#!/bin/sh
# platform: host-agnostic
rc=0
sh "$SHIPYARD_TEST_INPUT" || rc=$?
[ "$rc" -ne 0 ]
SUITE
printf '%s\n' 'crash	masked shell crash	portable-files	fixture:fixtures/child.sh	tests/crash.sh	-' \
 'child	checked child failure	portable-files	fixture:fixtures/child.sh	tests/observed-child.sh	-' > "$r/test-plan.tsv"
git -C "$r" add .
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
host=$(uname -s)/$(uname -m);case "$host" in Linux/aarch64)host=Linux/arm64;;esac
sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/snapshot" --tier checkout --host "$host" --out "$w/plan"
cp -R "$here/scripts" "$w/interrupted"
awk '{print} /^trap .*evidence_work/ {print "exit 0"}' "$here/scripts/policy/run-test-plan.sh" > "$w/interrupted/policy/run-test-plan.sh"
rc=0
(cd "$r" && sh "$w/interrupted/run-repo-tests.sh" --plan "$w/plan" --evidence "$w/unfinished") || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/unfinished" ] ||
 { echo "FAIL: premature runner success escaped its completion guard (exit $rc)";exit 1; }
rc=0
(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/plan" --evidence "$w/evidence") || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: expected a completed failing run, got $rc";exit 1; }
awk -F '\t' '$1=="observation" && $2=="crash" && $3=="fail" && $4=="0" {crash++}
 $1=="observation" && $2=="child" && $3=="pass" {child++}
 END{exit !(crash==1 && child==1)}' "$w/evidence/results.tsv" ||
 { echo 'FAIL: own crash and checked child did not have distinct outcomes';exit 1; }
rc=0
sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/plan" --evidence "$w/evidence" \
 --dist "$w/dist" --out "$w/report" || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: verifier returned $rc, expected a recorded failure";exit 1; }
awk -F '\t' '$1=="result" && $2=="crash-not-pass" && $3=="fail" {n++} END{exit n!=1}' "$w/report" ||
 { echo 'FAIL: verifier omitted the masked shell crash verdict';exit 1; }
printf 'PASS: test-evidence-crash\n'
