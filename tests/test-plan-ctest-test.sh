#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-plan.sh -- configured CTest observations are enumerated as data without running target commands.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/test-plan-ctest.XXXXXX")"; trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo"
printf 'configured build owner\n' > "$w/repo/CMakeLists.txt"
printf 'fixture bytes\n' > "$w/repo/input"
printf 'ctest:0:first observation\tfirst configured property\tportable-files\tfixture:input\tCMakeLists.txt\t-\nctest:1:second-observation\tsecond configured property\tportable-files\tfixture:input\tCMakeLists.txt\t-\n' > "$w/repo/test-plan.tsv"
git -C "$w/repo" add .
cat > "$w/ctest.json" <<'JSON'
{"kind":"ctestInfo","version":{"major":1,"minor":0},"tests":[{"name":"first observation","command":["/bin/sh","-c","exit 88"]},{"name":"second-observation","command":["/bin/sh","-c","exit 88"]}]}
JSON
sh "$here/scripts/policy/snapshot.sh" --root "$w/repo" --out "$w/snapshot"
S="$here/scripts/test-plan.sh"
rc=0; sh "$S" --root "$w/repo" --snapshot "$w/snapshot" --tier checkout --host Linux/x86_64 --ctest-json "$w/ctest.json" --out "$w/plan" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: CTest data plan exit $rc: $(cat "$w/error")"; exit 1; }
awk -F '\t' '$1=="observation" && $3=="selected" {n++} END {exit n!=2}' "$w/plan"
cat > "$w/extra.json" <<'JSON'
{"kind":"ctestInfo","version":{"major":1,"minor":0},"tests":[{"name":"first observation","command":["/bin/sh","-c","exit 88"]},{"name":"second-observation","command":["/bin/sh","-c","exit 88"]},{"name":"uncovered configured test","command":["/bin/sh","-c","exit 88"]}]}
JSON
rc=0; sh "$S" --root "$w/repo" --snapshot "$w/snapshot" --tier checkout --host Linux/x86_64 --ctest-json "$w/extra.json" --out "$w/extra-plan" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] || { echo 'FAIL: unaccounted configured CTest observation passed'; exit 1; }
sed 's|/bin/sh|/no/such/test-executable|g' "$w/ctest.json" > "$w/missing-executable.json"
rc=0; sh "$S" --root "$w/repo" --snapshot "$w/snapshot" --tier checkout --host Linux/x86_64 --ctest-json "$w/missing-executable.json" --out "$w/unbuilt-plan" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] || { echo 'FAIL: unbuilt configured CTest command was considered ready'; exit 1; }
printf 'warning after data\n' >> "$w/ctest.json"
rc=0; sh "$S" --root "$w/repo" --snapshot "$w/snapshot" --tier checkout --host Linux/x86_64 --ctest-json "$w/ctest.json" --out "$w/no-plan" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/no-plan" ] || exit 1
printf 'PASS: test-plan-ctest\n'
