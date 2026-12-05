#!/bin/sh
# platform: host-agnostic
# spec: scripts/run-repo-tests.sh and scripts/test-evidence.sh -- actual native-target execution observes bound compiled bytes on the declared host, and cannot promote missing or failed execution.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/runtime-evidence.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/tests/fixtures" "$w/dist"
cat > "$r/tests/fixtures/program.c" <<'PROGRAM'
#include <stdio.h>
#ifndef RESULT
#define RESULT 0
#endif
int main(void) { puts("measured native behavior"); return RESULT; }
PROGRAM
printf '#!/bin/sh\n# platform: host-agnostic\n"$SHIPYARD_TEST_INPUT"\n' > "$r/tests/native.sh"
printf 'native\tcompiled native behavior succeeds\tartifact,native-target\tartifact:program\ttests/native.sh\t-\n' > "$r/test-plan.tsv"
host=$(uname -s)/$(uname -m);minimum=-
# platform: guarded macOS-only call -- Darwin host branch
case "$host" in */aarch64)host=Linux/arm64;;Darwin/*)minimum=$(sw_vers -productVersion);;esac
printf 'target\t%s\t%s\n' "$host" "$minimum" > "$r/test-target.tsv"
git -C "$r" add .
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
source=$(shasum -a 256 < "$w/source" | cut -c1-64)
for result in 0 1 77;do
 expected=0;[ "$result" = 0 ] || expected=1
 cc -DRESULT="$result" "$r/tests/fixtures/program.c" -o "$w/dist/program"
 artifact=$(shasum -a 256 < "$w/dist/program" | cut -c1-64)
 printf 'schema\tshipyard-artifact-bindings/v1\nidentity\tsource-snapshot-sha256\t%s\nartifact\tprogram\t%s\t%s\nend\t2\n' "$source" "$w/dist/program" "$artifact" > "$w/$result.bindings"
 sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/source" --tier runtime --host "$host" --artifacts "$w/$result.bindings" --out "$w/$result.plan"
 rc=0;(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/$result.plan" --artifacts "$w/$result.bindings" --dist "$w/dist" --evidence "$w/$result.evidence") > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: native producer returned $rc expected $expected";cat "$w/error";exit 1; }
 rc=0;sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/$result.plan" --evidence "$w/$result.evidence" --dist "$w/dist" --out "$w/$result.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: native consumer returned $rc expected $expected";cat "$w/error";exit 1; }
 if [ "$result" = 77 ];then
  awk -F '\t' '$1=="observation" && $2=="native" && $3=="fail" && $4==77 {failed++} END{exit failed!=1}' "$w/$result.evidence/results.tsv"
 fi
 awk -F '\t' '$1=="identity" && $2=="tier" && $3=="runtime" {ok=1} END{exit !ok}' "$w/$result.report" || { echo 'FAIL: native report lost runtime tier';exit 1; }
done
printf 'PASS: test-evidence-runtime\n'
