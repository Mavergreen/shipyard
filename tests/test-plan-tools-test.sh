#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-plan.sh -- missing Bats is not proof, and argv data never executes during planning.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/test-plan-tools.XXXXXX")"; trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo"; mkdir -p "$w/repo/tests" "$w/tools"
printf '#!/bin/sh\n# platform: host-agnostic\nexit 88\n' > "$w/repo/tests/portable.sh"
printf '#!/usr/bin/env bats\n# platform: host-agnostic\n@test "must not run" { exit 88; }\n' > "$w/repo/tests/portable.bats"
printf 'fixture\n' > "$w/repo/input"
printf '$(touch %s/executed)\n' "$w" > "$w/repo/argv"
printf 'shell\tfixture remains inspectable\tportable-files\tfixture:input\ttests/portable.sh\targv\nbats\tBats fixture remains inspectable\tportable-files\tfixture:input\ttests/portable.bats\t-\n' > "$w/repo/test-plan.tsv"
git -C "$w/repo" add .
for tool in awk sh tr cmp shasum dirname mktemp cp mv rm sort cat sed perl find stat xargs wc mkdir; do ln -s "$(command -v "$tool")" "$w/tools/$tool"; done
S="$here/scripts/test-plan.sh"
run() {
 want=$1; name=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$w/repo" --out "$w/$name.snapshot"
 rc=0; PATH="$w/tools" sh "$S" --root "$w/repo" --snapshot "$w/$name.snapshot" --tier checkout --host Linux/x86_64 --out "$w/$name.plan" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: planner tools $name exit $rc, want $want: $(cat "$w/error")"; exit 1; }
 [ ! -e "$w/executed" ] || { echo 'FAIL: planner executed argv data'; exit 1; }
}
run 2 missing-bats
printf '#!/bin/sh\nexit 99\n' > "$w/tools/bats"; chmod +x "$w/tools/bats"
run 0 tools-present
printf 'malformed%%ZZ\n' > "$w/repo/argv"
run 2 malformed-argv
printf 'PASS: test-plan-tools\n'
