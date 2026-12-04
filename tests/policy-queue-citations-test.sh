#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/checkout.sh -- tracked authored citations include wrapped comment lines and never dereference links.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-queue-citations.XXXXXX");trap 'rm -rf "$w"' EXIT
r="$w/repo";policy_fixture "$r"
fail() { printf 'FAIL: policy-queue-citations: %s\n' "$*" >&2;exit 1; }
run() {
 expected_exit=$1;expected_verdict=$2;subject=$3
 status=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/results" || status=$?
 [ "$status" = "$expected_exit" ] || fail "exit $status, expected $expected_exit"
 sh "$here/scripts/policy/format.sh" validate "$w/results" || fail 'incomplete public report'
 awk -F '\t' -v verdict="$expected_verdict" -v subject="$subject" '
  $1=="result" && $2=="no-queue-citations" && $3==verdict && $4==subject {n++}
  END{exit n!=1}' "$w/results" || fail "missing $expected_verdict for $subject"
}
printf 'Keep the queue local.\n#123 is a GitHub issue.\n' > "$r/reason"
git -C "$r" add reason
run 0 pass .
printf '%s\n' '# Design background is in the QUEUE.md' '# #123' > "$r/reason"
run 1 fail reason
printf '%s\n' 'Background is in the BACKLOG' '// #456' > "$r/reason"
run 1 fail reason
printf 'Public references stay resolvable.\n' > "$r/reason"
printf '%s %s\n' QUEUE.md '#123' > "$w/external-file"
ln -s "$w/external-file" "$r/link"
git -C "$r" add link
run 0 pass .
rm "$r/link";ln -s "$(printf '%s %s' QUEUE.md '#123')" "$r/link"
run 1 fail link
printf 'PASS: policy-queue-citations\n'
