#!/bin/sh
# platform: host-agnostic
# spec: scripts/run-repo-tests.sh and scripts/test-evidence.sh -- observe verified prepared bytes, and reject stale preparation before executing any subject.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/source_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/source-evidence.XXXXXX");trap 'rm -rf "$w"' EXIT
source_fixture "$w";r=$w/repo
mkdir "$r/tests" "$w/dist"
cat > "$r/tests/prepared.sh" <<'SUITE'
#!/bin/sh
# platform: host-agnostic
[ "$(cat "$SHIPYARD_TEST_INPUT/value.txt")" = 'alpha patched' ]
SUITE
printf 'patches\tobserve prepared patch behavior\tprepared-source\tsource:alpha\ttests/prepared.sh\t-\n' > "$r/test-plan.tsv"
git -C "$r" add .
sh "$here/scripts/prepare-product-sources.sh" --root "$r" --inputs inputs.tsv --out "$w/prepared" --manifest "$w/manifest" > "$w/preparation.log" 2>&1
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
host=$(uname -s)/$(uname -m);case "$host" in */aarch64)host=Linux/arm64;;esac
sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/source" --tier source --host "$host" --prepared "$w/prepared" --out "$w/plan"
rc=0;(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/plan" --prepared "$w/prepared" --evidence "$w/evidence") > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: prepared observation producer returned $rc";cat "$w/error";exit 1; }
sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/plan" --prepared "$w/prepared" --evidence "$w/evidence" --dist "$w/dist" --out "$w/report" || { echo 'FAIL: prepared observation consumer';exit 1; }
printf 'changed prepared bytes\n' > "$w/prepared/alpha/value.txt"
rc=0;sh "$here/scripts/test-evidence.sh" verify --root "$r" --plan "$w/plan" --prepared "$w/prepared" --evidence "$w/evidence" --dist "$w/dist" --out "$w/stale-report" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/stale-report" ] || { echo 'FAIL: stale prepared evidence accepted';exit 1; }
rc=0;(cd "$r" && sh "$here/scripts/run-repo-tests.sh" --plan "$w/plan" --prepared "$w/prepared" --evidence "$w/stale-evidence") > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/stale-evidence" ] || { echo 'FAIL: stale preparation reached execution';exit 1; }
printf 'PASS: test-evidence-source\n'
