#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-plan.sh -- prepared-source observations use the verified shared source context, never a directory-name guess.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/source_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/test-plan-source.XXXXXX")"; trap 'rm -rf "$w"' EXIT
source_fixture "$w"; mkdir "$w/repo/tests"
printf '#!/bin/sh\n# platform: host-agnostic\nexit 88\n' > "$w/repo/tests/prepared.sh"
printf 'patches\tpatch behavior matches prepared upstream\tprepared-source\tsource:alpha\ttests/prepared.sh\t-\n' > "$w/repo/test-plan.tsv"
git -C "$w/repo" add .
sh "$here/scripts/prepare-product-sources.sh" --root "$w/repo" --inputs inputs.tsv --out "$w/prepared" --manifest "$w/manifest" > "$w/preparation.log" 2>&1
sh "$here/scripts/policy/snapshot.sh" --root "$w/repo" --out "$w/snapshot"
S="$here/scripts/test-plan.sh"
sh "$S" --root "$w/repo" --snapshot "$w/snapshot" --tier source --host Linux/x86_64 --prepared "$w/prepared" --out "$w/plan"
awk -F '\t' '$1=="observation" && $2=="patches" && $3=="selected" && length($12)==64 {ok=1} END {exit !ok}' "$w/plan"
printf 'changed prepared bytes\n' > "$w/prepared/alpha/value.txt"
rc=0; sh "$S" --root "$w/repo" --snapshot "$w/snapshot" --tier source --host Linux/x86_64 --prepared "$w/prepared" --out "$w/no-plan" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/no-plan" ] || { echo 'FAIL: changed prepared source was treated as ready'; exit 1; }
printf 'PASS: test-plan-source\n'
