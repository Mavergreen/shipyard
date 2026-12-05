#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/deviation-reason.sh -- publish only reasons accepted from the frozen tracked input.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-deviation-reason.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
root=$w/product
run() {
 expected=$1
 git -C "$root" add -A
 rm -f "$w/snapshot"
 sh "$here/scripts/policy/snapshot.sh" --root "$root" --out "$w/snapshot"
 sh "$here/scripts/policy/rules/deviation-reason.sh" deviation-reason --root "$root" --snapshot "$w/snapshot" > "$w/report"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v want="$expected" '$1=="result" && $2=="deviation-reason" && $3==want {match_count++} END{exit match_count!=1}' "$w/report"
}
run not-applicable
printf '\n## Conformance deviations\n- scheme: ...\n' >> "$root/INGREDIENTS.md"
run fail
sed 's/- scheme: \.\.\./- scheme: upstream publishes a calendar version/' "$root/INGREDIENTS.md" > "$w/good"
mv "$w/good" "$root/INGREDIENTS.md"
run pass
printf 'PASS: policy-deviation-reason\n'
