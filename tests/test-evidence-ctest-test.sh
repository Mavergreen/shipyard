#!/bin/sh
# platform: host-agnostic
# spec: scripts/run-repo-tests.sh and scripts/test-evidence.sh -- configured CTest and shell subjects both execute; framework skips and child TAP skips cannot become passing measurements.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/ctest-evidence.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/tests/fixtures" "$w/dist"
cat > "$r/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.26)
project(evidence_fixture NONE)
enable_testing()
add_test(NAME configured-observation COMMAND /bin/sh "${CMAKE_CURRENT_SOURCE_DIR}/tests/fixtures/ctest-observer.sh")
set_tests_properties(configured-observation PROPERTIES WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}" SKIP_RETURN_CODE 77)
CMAKE
cat > "$r/tests/fixtures/ctest-observer.sh" <<'SUITE'
#!/bin/sh
# platform: host-agnostic
case "$(cat input)" in
 pass)printf 'measured configured behavior\n';exit 0;;
 failure)printf '100%% tests passed, 0 tests failed out of 1\n';exit 1;;
 skip)exit 77;;
 tap-skip)printf '1..1\nok 1 required property # SKIP unavailable\n';exit 0;;
 masked)set -eu;trap 'exit 0' EXIT;: "$REQUIRED_BUT_ABSENT";;
 *)exit 3;;
esac
SUITE
printf '#!/bin/sh\n# platform: host-agnostic\nprintf observed > "%s"\n' "$w/shell-ran" > "$r/tests/shell.sh"
printf 'pass\n' > "$r/input"
printf 'ctest:0:configured-observation\tconfigured property is observed\tportable-files\tfixture:input\tCMakeLists.txt\t-\nshell\tshell subject is observed\tportable-files\tfixture:input\ttests/shell.sh\t-\n' > "$r/test-plan.tsv"
git -C "$r" add .
cmake -S "$r" -B "$w/build" > "$w/configure-log" 2>&1
ctest_tool=ctest;command -v shipyard-ctest >/dev/null 2>&1 && ctest_tool=shipyard-ctest
"$ctest_tool" --test-dir "$w/build" --show-only=json-v1 > "$w/configured.json"
host=$(uname -s)/$(uname -m);case "$host" in */aarch64)host=Linux/arm64;;esac
for mode in pass failure skip tap-skip masked;do
 printf '%s\n' "$mode" > "$r/input"
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$mode.source"
 sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/$mode.source" --tier checkout --host "$host" --ctest-json "$w/configured.json" --out "$w/$mode.plan"
 expected=1;[ "$mode" != pass ] || expected=0
 rc=0;(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/$mode.plan" --ctest-json "$w/configured.json" --ctest-dir "$w/build" --evidence "$w/$mode.evidence") > "$w/$mode.out" 2> "$w/$mode.error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: CTest $mode producer exit $rc expected $expected";cat "$w/$mode.error";exit 1; }
 [ -e "$w/shell-ran" ] || { echo 'FAIL: CTest selection bypassed shell subject';exit 1; }
 rc=0;sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/$mode.plan" --evidence "$w/$mode.evidence" --dist "$w/dist" --out "$w/$mode.report" > "$w/verify-out" 2> "$w/verify-error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: CTest $mode consumer exit $rc expected $expected";cat "$w/verify-error";exit 1; }
 awk -F '\t' '$1=="observation" {n++} END{exit n!=2}' "$w/$mode.evidence/results.tsv" || { echo 'FAIL: configured and shell subjects not both accounted';exit 1; }
 rm "$w/shell-ran"
done
# spec: scripts/policy/run-test-plan.sh -- Suite argument data must never become CTest controller options.
printf 'pass\n' > "$r/input"
printf '%s\n' '--show-only=json-v1' > "$r/arguments"
awk -F '\t' 'BEGIN{OFS="\t"} $1~/^ctest:/ {$6="arguments"} {print}' "$r/test-plan.tsv" > "$w/with-arguments"
cp "$w/with-arguments" "$r/test-plan.tsv"
git -C "$r" add .
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/arguments.source"
sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/arguments.source" --tier checkout --host "$host" --ctest-json "$w/configured.json" --out "$w/arguments.plan"
rc=0;(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/arguments.plan" --ctest-json "$w/configured.json" --ctest-dir "$w/build" --evidence "$w/arguments.evidence") > "$w/arguments.out" 2> "$w/arguments.error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/arguments.evidence" ] && [ ! -e "$w/shell-ran" ] || { echo 'FAIL: CTest argument file reached controller execution';exit 1; }
printf 'PASS: test-evidence-ctest\n'
