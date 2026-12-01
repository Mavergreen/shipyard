#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/evaluate.sh -- failed publication leaves an existing report complete and unchanged.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-report.XXXXXX")"; trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo"
sh "$here/scripts/policy/snapshot.sh" --root "$w/repo" --out "$w/snapshot"
printf 'existing report\n' > "$w/report"; cp "$w/report" "$w/expected"
mkdir "$w/bin"
printf '#!/bin/sh\nprintf "partial report\\n" > "$2"\nexit 1\n' > "$w/bin/cp"; chmod +x "$w/bin/cp"
rc=0
PATH="$w/bin:$PATH" sh "$here/scripts/policy/evaluate.sh" --root "$w/repo" --snapshot "$w/snapshot" --report "$w/report" --kind product > "$w/out" 2> "$w/err" || rc=$?
[ "$rc" != 0 ] || { echo 'FAIL: partial copy passed'; exit 1; }
cmp -s "$w/report" "$w/expected" || { echo 'FAIL: failed copy replaced complete report'; exit 1; }
[ "$(find "$w" -name 'report.pending.*' -print | wc -l | tr -d ' ')" = 0 ] || { echo 'FAIL: pending report leaked'; exit 1; }
printf 'PASS: policy-report\n'
