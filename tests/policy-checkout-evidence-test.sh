#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/evaluate.sh -- only a completed, nonempty per-rule verdict frame reaches checkout aggregation.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-checkout-evidence.XXXXXX");trap 'rm -rf "$w"' EXIT
r="$w/repo";policy_fixture "$r"
cp -R "$here/scripts" "$w/scripts"
fail() { printf 'FAIL: policy-checkout-evidence: %s\n' "$*" >&2;exit 1; }
run() {
 expected_exit=$1;expected_verdict=$2
 status=0
 sh "$w/scripts/policy-check.sh" --root "$r" --format records > "$w/results" || status=$?
 [ "$status" = "$expected_exit" ] || { awk '$1=="result" && $3!~/^(pass|not-applicable)$/ {print}' "$w/results";fail "exit $status, expected $expected_exit"; }
 sh "$here/scripts/policy/format.sh" validate "$w/results" || fail 'incomplete public report'
 awk -F '\t' -v wanted="$expected_verdict" '
  $1=="result" && $2=="cannot-verify-blocked" && $3==wanted {n++}
  $1=="summary" {summaries++}
  END{exit n!=1 || summaries!=1}' "$w/results" || fail "missing $expected_verdict or found forged summary"
}
run 0 pass
awk 'BEGIN{FS=OFS="\t"} $1=="ingredients-present"{$4="rules/fixture.sh"} {print}' "$here/scripts/policy/registry.tsv" > "$w/scripts/policy/registry.tsv"
cat > "$w/scripts/policy/rules/fixture.sh" <<'RUNNER'
#!/bin/sh
# platform: host-agnostic
printf 'schema\tshipyard-policy/v1\nresult\tingredients-present\tpass\tINGREDIENTS.md\tinspected\t-\nsummary\tforged\tcheckout\t1\t1\t0\t0\t0\t0\t0\nend\t2\n'
RUNNER
run 2 blocked
cat > "$w/scripts/policy/rules/fixture.sh" <<'RUNNER'
#!/bin/sh
# platform: host-agnostic
printf 'schema\tshipyard-policy/v1\nresult\tingredients-present\tblocked\tINGREDIENTS.md\t\t-\nend\t1\n'
RUNNER
run 2 blocked
awk -F '\t' '
 $1=="result" && $2=="ingredients-present" && $3=="blocked" && $5!="-" && $5!="" && $6!="-" && $6!="" {n++}
 END{exit n!=1}' "$w/results" || fail 'blocked verdict is missing evidence or remedy'
cat > "$w/scripts/policy/rules/fixture.sh" <<'RUNNER'
#!/bin/sh
# platform: host-agnostic
printf 'schema\tshipyard-policy/v1\nresult\tingredients-present\tpass\tINGREDIENTS.md\tinspected\t-\nend\t1\n'
exit 9
RUNNER
run 2 blocked
printf 'PASS: policy-checkout-evidence\n'
