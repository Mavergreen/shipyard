#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-plan.sh -- capabilities select observations; broad host labels never silently remove coverage.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/test-plan.XXXXXX")"; trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo"
mkdir -p "$w/repo/tests/fixtures"
printf 'fixture bytes\n' > "$w/repo/tests/fixtures/input"
printf '#!/bin/sh\n# platform: host-agnostic\nexit 0\n' > "$w/repo/tests/patch-test.sh"
printf '#!/bin/sh\n# platform: macOS-only -- historical artifact inspection label\nexit 0\n' > "$w/repo/tests/artifact-test.sh"
printf 'patch\tpatches apply to the pinned source\tportable-files\tfixture:tests/fixtures/input\ttests/patch-test.sh\t-\nartifact\tartifact slices match requested architectures\tartifact,macho-reader\tartifact:program\ttests/artifact-test.sh\t-\n' > "$w/repo/test-plan.tsv"
git -C "$w/repo" add .
S="$here/scripts/test-plan.sh"
fail() { echo "FAIL: test-plan: $*" >&2; exit 1; }
run() {
 want=$1; tier=$2; name=$3
 sh "$here/scripts/policy/snapshot.sh" --root "$w/repo" --out "$w/$name.snapshot"
 rc=0; sh "$S" --root "$w/repo" --snapshot "$w/$name.snapshot" --tier "$tier" --host Linux/x86_64 --out "$w/$name.plan" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$want" ] || fail "$name exit $rc, want $want: $(cat "$w/err")"
}
run 2 checkout broad-label
digest="$(shasum -a 256 < "$w/repo/tests/artifact-test.sh" | cut -c1-64)"
printf 'tests/artifact-test.sh\t%s\tartifact,macho-reader\treplaces broad host exclusion\ttests/fixtures/input\n' "$digest" > "$w/repo/test-capability-decisions.tsv"
git -C "$w/repo" add test-capability-decisions.tsv
run 0 checkout fast
awk -F '\t' '$1=="observation" && $2=="patch" && $3=="selected" {selected=1} $1=="observation" && $2=="artifact" && $3=="deferred" && $6!="-" {deferred=1} END {exit !(selected && deferred)}' "$w/fast.plan" || fail 'Linux must select portable patches and name the later artifact owner'
run 2 artifact missing-artifact
printf '#!/bin/sh\n# platform: host-agnostic\nexit 0\n' > "$w/repo/tests/forgotten.sh"; git -C "$w/repo" add tests/forgotten.sh
run 1 checkout uncovered
rm "$w/repo/tests/forgotten.sh"; git -C "$w/repo" rm -q --cached tests/forgotten.sh
sed 's/portable-files/unknown-capability/' "$w/repo/test-plan.tsv" > "$w/unknown"; cp "$w/unknown" "$w/repo/test-plan.tsv"
run 2 checkout unknown-capability
policy_fixture "$w/empty-repo"
: > "$w/empty-repo/test-plan.tsv"; git -C "$w/empty-repo" add test-plan.tsv
sh "$here/scripts/policy/snapshot.sh" --root "$w/empty-repo" --out "$w/empty.snapshot"
rc=0; sh "$S" --root "$w/empty-repo" --snapshot "$w/empty.snapshot" --tier checkout --host Linux/x86_64 --out "$w/empty.plan" > "$w/out" 2> "$w/err" || rc=$?
[ "$rc" = 2 ] || fail 'an empty set of observations became passing coverage'
printf 'PASS: test-plan\n'
