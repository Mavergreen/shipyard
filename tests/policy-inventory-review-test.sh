#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/review-inventory.sh -- unreviewed source mappings cannot satisfy inventory acceptance.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-review.XXXXXX")"; trap 'rm -rf "$w"' EXIT
S="$here/scripts/policy/review-inventory.sh"
run() { want=$1; shift; rc=0; sh "$S" "$@" > "$w/out" 2> "$w/err" || rc=$?; [ "$rc" = "$want" ] || { cat "$w/out" "$w/err"; echo "FAIL: review exit $rc, want $want"; exit 1; }; }
printf 'unit:1\tdigest\taction\tcontract\tcheckout\tinventoried\toperation\treason\n' > "$w/ledger"
printf 'review evidence\n' > "$w/evidence"
printf 'unit:1\tdigest\tpending\t-\n' > "$w/reviews"
run 2 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
printf 'unit:1\tdigest\taccepted\tevidence\n' > "$w/reviews"
run 0 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
printf 'unit:1\tstale\taccepted\tevidence\n' > "$w/reviews"
run 2 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
printf 'unit:1\tdigest\trejected\tevidence\n' > "$w/reviews"
run 1 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
: > "$w/reviews"
run 2 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
run 2 --ledger "$here/scripts/policy/obligations.tsv" --reviews "$here/scripts/policy/inventory-reviews.tsv" --evidence-root "$here"
grep -q 'pending' "$w/out" || { echo 'FAIL: current inventory must explicitly remain pending'; exit 1; }
printf 'PASS: policy-inventory-review\n'
