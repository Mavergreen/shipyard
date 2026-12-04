#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/registry.sh -- a persisted implemented rule includes its tracked explanation, runner and fixture suite.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-rule-metadata.XXXXXX");trap 'rm -rf "$w"' EXIT
r="$w/repo";policy_fixture "$r"
fail() { printf 'FAIL: policy-rule-metadata: %s\n' "$*" >&2;exit 1; }
run() {
 expected_exit=$1;expected_verdict=$2;subject=$3
 status=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/results" || status=$?
 [ "$status" = "$expected_exit" ] || { awk '$1=="result" && $3!~/^(pass|not-applicable)$/ {print}' "$w/results";fail "exit $status, expected $expected_exit"; }
 sh "$here/scripts/policy/format.sh" validate "$w/results" || fail 'incomplete public report'
 awk -F '\t' -v verdict="$expected_verdict" -v subject="$subject" '
  $1=="result" && $2=="rule-explanation-fixtures" && $3==verdict && $4==subject {n++}
  END{exit n!=1}' "$w/results" || fail "missing $expected_verdict for $subject"
}
run 0 not-applicable .
mkdir -p "$r/scripts/policy/explain" "$r/scripts/policy/rules" "$r/tests"
printf 'example-rule\tcheckout\talways\trules/example.sh\tpath\tnone\texample-rule.md\timplemented\tcheck\tcheckout\t-\ttests/example-test.sh\n' > "$r/scripts/policy/registry.tsv"
printf '# example-rule\n\nThe shared check explains its verdict and remedy.\n' > "$r/scripts/policy/explain/example-rule.md"
printf '#!/bin/sh\n# platform: host-agnostic\nexit 99\n' > "$r/scripts/policy/rules/example.sh"
printf '#!/bin/sh\n# platform: host-agnostic\nexit 99\n' > "$r/tests/example-test.sh"
git -C "$r" add scripts tests
run 0 pass scripts/policy/registry.tsv
git -C "$r" rm --cached -q tests/example-test.sh
run 1 fail tests/example-test.sh
git -C "$r" add tests/example-test.sh
mv "$r/scripts/policy/explain/example-rule.md" "$w/referent"
ln -s "$w/referent" "$r/scripts/policy/explain/example-rule.md"
git -C "$r" add scripts/policy/explain/example-rule.md
run 1 fail scripts/policy/explain/example-rule.md
printf 'PASS: policy-rule-metadata\n'
