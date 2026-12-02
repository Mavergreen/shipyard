#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/run-test-plan.sh and scripts/test-evidence.sh -- candidate PATH tools must never run in the credential-bearing parent or choose the measurement interpreter.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/evidence-path.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir "$r/tests" "$r/bin" "$w/dist"
printf '#!/bin/sh\n# platform: host-agnostic\n[ "${GH_TOKEN+x}" != x ] && [ "${GITHUB_TOKEN+x}" != x ]\n' > "$r/tests/observed.sh"
for tool in sh dirname basename git mktemp cp;do
 printf '#!/bin/sh\nprintf executed > "%s"\nexit 0\n' "$w/candidate-tool-ran" > "$r/bin/$tool";chmod +x "$r/bin/$tool"
done
printf 'fixture\n' > "$r/input"
printf 'observed\tisolated actual observation\tportable-files\tfixture:input\ttests/observed.sh\t-\n' > "$r/test-plan.tsv"
git -C "$r" add .
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
host=$(uname -s)/$(uname -m);case "$host" in */aarch64)host=Linux/arm64;;esac
sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/source" --tier checkout --host "$host" --out "$w/plan"
rc=0;(cd "$r" && PATH="$r/bin:$PATH" GH_TOKEN=fixture-not-secret GITHUB_TOKEN=fixture-not-secret /bin/sh "$here/scripts/run-repo-tests.sh" --plan "$w/plan" --evidence "$w/evidence") > "$w/out" 2> "$w/error" || rc=$?
[ ! -e "$w/candidate-tool-ran" ] || { echo 'FAIL: candidate PATH tool executed in evidence operation';exit 1; }
[ "$rc" = 0 ] || { echo "FAIL: isolated evidence runner exit $rc";cat "$w/error";exit 1; }
rc=0;PATH="$r/bin:$PATH" GH_TOKEN=fixture-not-secret /bin/sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/plan" --evidence "$w/evidence" --dist "$w/dist" --out "$w/report" > "$w/verify-out" 2> "$w/verify-error" || rc=$?
[ ! -e "$w/candidate-tool-ran" ] && [ "$rc" = 0 ] || { echo "FAIL: evidence verification used candidate host tools (exit $rc)";cat "$w/verify-error";exit 1; }
printf 'PASS: test-evidence-path\n'
