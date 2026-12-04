#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/authored-source.sh -- an old shared command is a violation, while source examples and unrelated names remain valid.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-helper-names.XXXXXX");trap 'rm -rf "$w"' EXIT
r="$w/repo";policy_fixture "$r"
fail() { printf 'FAIL: policy-shell-helper-names: %s\n' "$*" >&2;exit 1; }
run() {
 expected_exit=$1;expected_verdict=$2;subject=$3
 status=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/results" || status=$?
 [ "$status" = "$expected_exit" ] || { awk '$1=="result" && $3!~/^(pass|not-applicable)$/ {print}' "$w/results";fail "exit $status, expected $expected_exit"; }
 sh "$here/scripts/policy/format.sh" validate "$w/results" || fail 'incomplete public report'
 awk -F '\t' -v verdict="$expected_verdict" -v subject="$subject" '
  $1=="result" && $2=="shell-helper-names" && $3==verdict && $4==subject {n++}
  END{exit n!=1}' "$w/results" || fail "missing $expected_verdict for $subject"
}
run 0 not-applicable .
cat > "$r/build recipe.sh" <<'SOURCE'
#!/bin/sh
# platform: host-agnostic
# mav_fetch_verified only appears as a historical spelling here.
printf '%s\n' "mav_fetch_verified as prose"
cat <<'EXAMPLE'
mav_fetch_verified url digest
EXAMPLE
mav_private() { :; }
mav_private
shipyard_fetch_verified url digest
SOURCE
git -C "$r" add 'build recipe.sh'
run 0 pass .
printf '%s\n' 'VAR=1 command mav_fetch_verified url digest' >> "$r/build recipe.sh"
run 1 fail 'build recipe.sh:11'
printf '%s\n' '#!/bin/sh' '# platform: host-agnostic' 'mav_sdk_pin() { :; }' > "$r/build recipe.sh"
run 1 fail 'build recipe.sh:3'
printf 'PASS: policy-shell-helper-names\n'
