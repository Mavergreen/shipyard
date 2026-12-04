#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-shell-portability.sh -- older Bash must propagate failed nonfinal test assertions.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-shell-assertions.XXXXXX")
trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/tests" "$r/scripts"
printf '#!/bin/sh\n! true\n:\n' > "$r/scripts/ordinary-command.sh"
run() {
 want=$1;verdict=$2;rc=0
 git -C "$r" add .
 sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: expected exit $want, got $rc";cat "$w/error";awk -F '\t' '$1=="result" && $3~/^(fail|blocked)$/ {print}' "$w/report";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v result="$verdict" '$1=="result" && $2=="assertions-fail" && $3==result {n++} END{exit !n}' "$w/report" ||
  { echo "FAIL: missing assertions-fail $verdict";awk -F '\t' '$2=="assertions-fail" {print}' "$w/report";exit 1; }
}
cat > "$r/tests/subject.bats" <<'BATS'
#!/usr/bin/env bats
@test "consumed status" {
 [[ a = a ]] || false
 if ! false; then :; fi
 run ! false
 [[ a = a ]]
}
BATS
run 0 pass
cat > "$r/tests/subject.bats" <<'BATS'
#!/usr/bin/env bats
@test "masked status" {
 [[ a = b ]]  # This comment's || false text is inert.
 :; ! true; :
}
BATS
run 1 fail
awk -F '\t' '$1=="result" && $2=="assertions-fail" && $3=="fail" && $4=="tests/subject.bats" {n++} END{exit n!=2}' "$w/report" ||
 { echo 'FAIL: expected both unsafe assertions to be attributed to the Bats suite';exit 1; }
printf 'PASS: policy-shell-assertions\n'
