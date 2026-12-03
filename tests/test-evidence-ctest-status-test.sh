#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/ctest-contract.sh -- CTest properties that can turn a failed child into a successful observation require an explicit status adapter before any subjects execute.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/ctest-status.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/tests/fixtures"
cat > "$r/tests/fixtures/command.sh" <<'COMMAND'
#!/bin/sh
printf 'PASS output is not an exit status\n'
exit 1
COMMAND
printf 'bound input\n' > "$r/input"
printf 'ctest:0:observed\tconfigured command must complete\tportable-files\tfixture:input\tCMakeLists.txt\t-\n' > "$r/test-plan.tsv"
host=$(uname -s)/$(uname -m);case "$host" in */aarch64)host=Linux/arm64;;esac
for property in PASS_REGULAR_EXPRESSION WILL_FAIL;do
 cat > "$r/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.26)
project(status_fixture NONE)
enable_testing()
add_test(NAME observed COMMAND /bin/sh "${CMAKE_CURRENT_SOURCE_DIR}/tests/fixtures/command.sh")
CMAKE
 if [ "$property" = WILL_FAIL ];then value=TRUE;else value='PASS output';fi
 printf 'set_tests_properties(observed PROPERTIES %s "%s")\n' "$property" "$value" >> "$r/CMakeLists.txt"
 git -C "$r" add .
 cmake -S "$r" -B "$w/$property.build" > "$w/configure-log" 2>&1
 ctest_tool=ctest;command -v shipyard-ctest >/dev/null 2>&1 && ctest_tool=shipyard-ctest
 "$ctest_tool" --test-dir "$w/$property.build" --show-only=json-v1 > "$w/$property.json"
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$property.source"
 sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/$property.source" --tier checkout --host "$host" --ctest-json "$w/$property.json" --out "$w/$property.plan"
 rc=0;(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/$property.plan" --ctest-json "$w/$property.json" --ctest-dir "$w/$property.build" --evidence "$w/$property.evidence") > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/$property.evidence" ] || { echo "FAIL: $property promoted a failed child or executed without a registered status adapter (exit $rc)";cat "$w/error";exit 1; }
done
printf 'PASS: test-evidence-ctest-status\n'
