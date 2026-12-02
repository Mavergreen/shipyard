#!/bin/sh
# platform: host-agnostic
# spec: scripts/required-gate.sh -- the aggregate runtime gate uses the shared strict native JSON reader on every host.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/required-gate-native.XXXXXX");trap 'rm -rf "$w"' EXIT
mkdir "$w/bin"
printf '#!/bin/sh\nprintf invoked > "$REQUIRED_GATE_PYTHON_MARKER"\nexit 81\n' > "$w/bin/python3"
chmod +x "$w/bin/python3"
REQUIRED_GATE_PYTHON_MARKER=$w/python;export REQUIRED_GATE_PYTHON_MARKER
PATH="$w/bin:$PATH";export PATH
run() {
 want=$1;name=$2;raw=$3;rc=0
 NEEDS_JSON=$raw sh "$here/scripts/required-gate.sh" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/out" "$w/error";exit 1; }
 [ ! -e "$w/python" ] || { echo 'FAIL: gate invoked Python';exit 1; }
}
run 0 successful '{"build":{"result":"success"},"vm-test":{"result":"skipped","outputs":{"value":"ignored"}}}'
run 1 failed '{"build":{"result":"failure"},"vm-test":{"result":"skipped"}}'
grep '^::error::build failure$' "$w/out" >/dev/null
run 1 missing-result '{"build":{}}'
grep '^::error::build no result$' "$w/out" >/dev/null
run 2 empty '{}'
run 2 duplicate-job '{"build":{"result":"failure"},"build":{"result":"success"}}'
run 2 duplicate-result '{"build":{"result":"failure","result":"success"}}'
run 2 malformed '{"build":'
run 2 wrong-root '[{"result":"success"}]'
run 2 wrong-job-value '{"build":"success"}'
run 2 invalid-job-identity '{"build\n::notice::unexpected":{"result":"success"}}'
printf 'PASS: required-gate-native\n'
