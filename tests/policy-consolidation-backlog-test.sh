#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/policy-backlog-local.md -- keep known consolidation work durable and close declared landings with evidence.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/consolidation-backlog-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
root=$w/repo
mkdir -p "$root/scripts/policy"
g() { git -C "$root" -c user.name=Fixture -c user.email=fixture@example.invalid "$@"; }
g init -q
ledger=$root/scripts/policy/consolidation-backlog.tsv
printf 'previous-task\tlanded\tREADME.md\tPrevious task.\nnew-task\topen\t-\tOutstanding task.\n' > "$ledger"
printf 'Historical evidence\n' > "$root/README.md"
g add -A;g commit -qm base
before=$(g rev-parse HEAD)
run() {
 expected=$1;shift;rc=0
 sh "$SELF/scripts/policy/consolidation-backlog.sh" "$root" "$before" HEAD "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { cat "$w/report" "$w/error";printf 'want %s, got %s\n' "$expected" "$rc" >&2;exit 1; }
 if [ "$expected" != 2 ];then sh "$SELF/scripts/policy/format.sh" validate "$w/report";fi
}
run 0
run 1 new-task
grep -q 'declared landing remains open' "$w/report"
printf 'new-task\topen\t-\tOutstanding task.\n' > "$ledger"
g add -A;g commit -qm drop
run 1
grep -q 'published task is missing' "$w/report"
printf 'previous-task\topen\t-\tPrevious task.\nnew-task\topen\t-\tOutstanding task.\n' > "$ledger"
g add -A;g commit -qm reopen
run 1
grep -q 'landed task was reopened' "$w/report"
printf 'previous-task\tlanded\tREADME.md\tPrevious task.\nnew-task\tlanded\tdone.txt\tOutstanding task.\n' > "$ledger"
g add -A;g commit -qm 'Unverified landing'
run 2 new-task
printf 'Replayed evidence\n' > "$root/done.txt"
g add -A;g commit -qm 'Attach the shared evidence'
run 0 new-task
grep -q 'declared landing has tracked evidence' "$w/report"
run 1 missing-task
grep -q 'declared landing is absent from the backlog' "$w/report"
printf 'PASS: policy-consolidation-backlog\n'
