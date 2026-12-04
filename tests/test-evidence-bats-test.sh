#!/bin/sh
# platform: host-agnostic
# spec: scripts/run-repo-tests.sh and scripts/test-evidence.sh -- Bats suites require Bats to report every test case.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/test-bats-evidence.XXXXXX")
trap 'rm -rf "$w"' EXIT
: > "$w/empty"
classified=$(sh "$here/scripts/run-repo-tests.sh" --classify tests/subject.bats 0 "$w/empty")
[ "$classified" = fail ] || { echo 'FAIL: empty Bats output satisfied a required suite';exit 1; }
printf '1..2\nok 1 completed\n' > "$w/truncated"
classified=$(sh "$here/scripts/run-repo-tests.sh" --classify tests/subject.bats 0 "$w/truncated")
[ "$classified" = fail ] || { echo 'FAIL: incomplete Bats case coverage satisfied a required suite';exit 1; }

policy_fixture "$w/product";r=$w/product
mkdir "$r/tests" "$w/dist" "$w/replacement"
printf 'measured\n' > "$r/input"
cat > "$r/tests/subject.bats" <<'BATS'
#!/usr/bin/env bats
# platform: host-agnostic
@test "reads the actual bound fixture" {
 run cat "$SHIPYARD_TEST_INPUT"
 [ "$output" = measured ]
}
BATS
printf 'subject\tBats fixture behavior\tportable-files\tfixture:input\ttests/subject.bats\t-\n' > "$r/test-plan.tsv"
git -C "$r" add .
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
host=$(uname -s)/$(uname -m);case "$host" in Linux/aarch64)host=Linux/arm64;;esac
sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/snapshot" --tier checkout --host "$host" --out "$w/plan"
run() {
 name=$1;want=$2;rc=0
 (cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/plan" --evidence "$w/$name.evidence") || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: runner $name exited $rc, expected $want";exit 1; }
 rc=0
 sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/plan" --evidence "$w/$name.evidence" \
  --dist "$w/dist" --out "$w/$name.report" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: verifier $name exited $rc, expected $want";exit 1; }
}
expect() {
 awk -F '\t' -v status="$2" '$1=="result" && $2=="bats-required" {n++;if($3!=status)bad=1} END{exit !(n==1 && !bad)}' "$w/$1.report" ||
  { echo "FAIL: $1 did not report bats-required $2";cat "$w/$1.report";exit 1; }
}
run installed 0
expect installed pass
printf '#!/bin/sh\nexit 0\n' > "$w/replacement/bats"; chmod +x "$w/replacement/bats"
PATH="$w/replacement:$PATH" run empty-output 1
expect empty-output fail
printf 'PASS: test-evidence-bats\n'
