#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/shell.sh -- complete authored scripts and structured guest steps provide the checkout evidence for unread shell statuses.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-shell-contracts.XXXXXX")
trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/tests" "$r/.github/workflows"
run() {
 want=$1; verdict=$2; rc=0
 git -C "$r" add .
 sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" 2> "$w/error" || rc=$?
 [ "$want" = "$rc" ] || { echo "FAIL: expected $verdict, got exit $rc (wanted $want)";cat "$w/error";awk -F '\t' '$1=="result" && $3~/^(fail|blocked)$/ {print}' "$w/report";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="subshell-status-read" && $3==want {n++} END{exit !n}' "$w/report" ||
  { echo "FAIL: missing subshell-status-read $verdict";awk -F '\t' '$2=="subshell-status-read" {print}' "$w/report";exit 1; }
}
printf '#!/bin/sh\n( false )\n[ "$?" -eq 0 ] || exit 1\n:\n' > "$r/tests/script with spaces.sh"
cat > "$r/.github/workflows/ci.yml" <<'WORKFLOW'
name: CI
on: workflow_dispatch
jobs:
  guest:
    runs-on: ubuntu-latest
    steps:
      - run: '( false ); true'
      - uses: Mavergreen/mavericks-vm@v1
        with:
          run: '( false ) || exit 1; true'
      - uses: vendor/other-action@v1
        with:
          run: '( false ); true'
WORKFLOW
cp "$r/.github/workflows/ci.yml" "$w/original-workflow"
run 0 pass
printf '%s\n' '#!/bin/sh' '( false )' "printf '%s' '\$?'" > "$r/tests/script with spaces.sh"
run 1 fail
printf '#!/bin/sh\n( false ) || exit 1\n:\n' > "$r/tests/script with spaces.sh"
sed "s/( false ) || exit 1; true/( false ); true/" "$r/.github/workflows/ci.yml" > "$w/guest"
cp "$w/guest" "$r/.github/workflows/ci.yml"
run 1 fail
printf '#!/bin/sh\nprintf "%s\n" "unterminated\n' '%s' > "$r/tests/script with spaces.sh"
run 2 blocked
printf '#!/bin/sh\n( false ) # portability-ok: this test observes failure independently\n:\n' > "$r/tests/script with spaces.sh"
cp "$w/original-workflow" "$r/.github/workflows/ci.yml"
run 0 exempt-with-record
printf 'PASS: policy-shell-contracts\n'
