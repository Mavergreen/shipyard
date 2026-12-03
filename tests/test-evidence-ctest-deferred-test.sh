#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/ctest-contract.sh -- unsupported properties of deferred CTest subjects do not block selected portable observations or execute the deferred subject.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/ctest-deferred.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir "$w/dist"
cat > "$r/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.26)
project(deferred_fixture NONE)
enable_testing()
add_test(NAME portable COMMAND /bin/sh -c "exit 0")
add_test(NAME graphical COMMAND /bin/sh -c "exit 1")
set_tests_properties(graphical PROPERTIES ENVIRONMENT "GUI_CONTEXT=required")
CMAKE
printf 'bound fixture\n' > "$r/input"
printf 'ctest:0:portable\tportable behavior completes\tportable-files\tfixture:input\tCMakeLists.txt\t-\nctest:1:graphical\tgraphical behavior requires provider\tgui\tfixture:input\tCMakeLists.txt\t-\n' > "$r/test-plan.tsv"
git -C "$r" add .
cmake -S "$r" -B "$w/build" > "$w/configure-log" 2>&1
ctest_tool=ctest;command -v shipyard-ctest >/dev/null 2>&1 && ctest_tool=shipyard-ctest
"$ctest_tool" --test-dir "$w/build" --show-only=json-v1 > "$w/configured.json"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
host=$(uname -s)/$(uname -m);case "$host" in */aarch64)host=Linux/arm64;;esac
sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/source" --tier checkout --host "$host" --ctest-json "$w/configured.json" --out "$w/plan"
rc=0;(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/plan" --ctest-json "$w/configured.json" --ctest-dir "$w/build" --evidence "$w/evidence") > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: deferred CTest property blocked selected observation ($rc)";cat "$w/error";exit 1; }
sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/plan" --evidence "$w/evidence" --dist "$w/dist" --out "$w/report"
awk -F '\t' '$1=="observation" {n++;if($2!="ctest:0:portable" || $3!="pass")bad=1} END{exit bad || n!=1}' "$w/evidence/results.tsv" || { echo 'FAIL: deferred subject was executed or selected subject omitted';exit 1; }
awk -F '\t' '$1=="deferred" && $2=="ctest:1:graphical" && $3=="gui-observation" {ok=1} END{exit !ok}' "$w/report" || { echo 'FAIL: deferred provider disappeared';exit 1; }
# spec: scripts/policy/run-test-plan.sh -- The same unsupported property on a selected subject must still block all execution.
printf '\nset_tests_properties(portable PROPERTIES ENVIRONMENT "SELECTED_CONTEXT=required")\n' >> "$r/CMakeLists.txt"
cmake -S "$r" -B "$w/build" > "$w/reconfigure-log" 2>&1
"$ctest_tool" --test-dir "$w/build" --show-only=json-v1 > "$w/selected.json"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/selected.source"
sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/selected.source" --tier checkout --host "$host" --ctest-json "$w/selected.json" --out "$w/selected.plan"
rc=0;(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/selected.plan" --ctest-json "$w/selected.json" --ctest-dir "$w/build" --evidence "$w/selected.evidence") > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/selected.evidence" ] || { echo 'FAIL: unsupported selected CTest property reached execution';exit 1; }
printf 'PASS: test-evidence-ctest-deferred\n'
