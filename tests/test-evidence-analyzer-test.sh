#!/bin/sh
# platform: host-agnostic
# spec: scripts/run-repo-tests.sh -- an unavailable log analyzer cannot turn an unknown observation into PASS.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/evidence-analyzer.XXXXXX");trap 'rm -rf "$w"' EXIT
mkdir "$w/tools"
printf '#!/bin/sh\nexit 2\n' > "$w/tools/grep";chmod +x "$w/tools/grep"
: > "$w/log"
rc=0;PATH="$w/tools:$PATH" sh "$here/scripts/run-repo-tests.sh" --classify tests/measurement.sh 0 "$w/log" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/out" ] || { echo "FAIL: unknown log analysis became a pass (exit $rc: $(cat "$w/out"))";exit 1; }
mkdir -p "$w/repo/scripts" "$w/repo/tests"
cp "$here/scripts/run-repo-tests.sh" "$here/scripts/host-of.sh" "$w/repo/scripts/"
printf '#!/bin/sh\n# platform: host-agnostic\nexit 0\n' > "$w/repo/tests/measured.sh"
rc=0;(cd "$w/repo" && PATH="$w/tools:$PATH" sh scripts/run-repo-tests.sh --strict-host) > "$w/legacy-out" 2> "$w/legacy-error" || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: legacy strict runner accepted unavailable log analysis (exit $rc)";cat "$w/legacy-out";exit 1; }
# spec: https://testanything.org/tap-specification.html -- SKIP directives ignore case and test point numbers can be omitted.
for point in 'ok 1 property # SKIP unavailable' 'ok - property # skip unavailable' '    ok 1 nested # Skip unavailable' '1..0 # SKIP unavailable' '1..0';do
 printf '%s\n' "$point" > "$w/log"
 sh "$here/scripts/run-repo-tests.sh" --classify tests/measurement.sh 0 "$w/log" > "$w/tap-out"
 [ "$(cat "$w/tap-out")" = fail ] || { echo "FAIL: required TAP skip was accepted: $point";exit 1; }
done
printf 'PASS: test-evidence-analyzer\n'
