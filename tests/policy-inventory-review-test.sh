#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/review-inventory.sh -- unreviewed source mappings cannot satisfy inventory acceptance.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-review.XXXXXX")"; trap 'rm -rf "$w"' EXIT
S="$here/scripts/policy/review-inventory.sh"
run() { want=$1; shift; rc=0; sh "$S" --source "$w/source" --registry "$w/registry.tsv" "$@" > "$w/out" 2> "$w/err" || rc=$?; [ "$rc" = "$want" ] || { cat "$w/out" "$w/err"; echo "FAIL: review exit $rc, want $want"; exit 1; }; }
printf '# Unit\n' > "$w/source"
digest="$(shasum -a 256 "$w/source" | cut -d' ' -f1)"
printf 'unit:1\t%s\taction\tcontract\tcheckout\tinventoried\toperation\treason\n' "$digest" > "$w/ledger"
mapping_digest="$(shasum -a 256 "$w/ledger" | cut -d' ' -f1)"
mkdir "$w/explain"; printf 'reason\n' > "$w/explain/contract.md"
printf 'contract\tcheckout\tall\t-\tpath\tnone\tcontract.md\tplanned\tcheck\tcheckout\t-\tfixture\n' > "$w/registry.tsv"
printf 'review evidence\n' > "$w/evidence"
printf 'unit:1\t%s\t%s\tpending\t-\n' "$digest" "$mapping_digest" > "$w/reviews"
run 2 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
printf 'unit:1\t%s\t%s\taccepted\tevidence\n' "$digest" "$mapping_digest" > "$w/reviews"
run 0 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
cp "$w/ledger" "$w/original-ledger"
sed 's/reason$/changed rationale/' "$w/original-ledger" > "$w/ledger"
run 2 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
cp "$w/original-ledger" "$w/ledger"
printf 'unit:1\tstale\t%s\taccepted\tevidence\n' "$mapping_digest" > "$w/reviews"
run 2 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
printf 'unit:1\t%s\t%s\trejected\tevidence\n' "$digest" "$mapping_digest" > "$w/reviews"
run 1 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
: > "$w/reviews"
run 2 --ledger "$w/ledger" --reviews "$w/reviews" --evidence-root "$w"
run 0 --source "$here/claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md" --registry "$here/scripts/policy/registry.tsv" --ledger "$here/scripts/policy/obligations.tsv" --reviews "$here/scripts/policy/inventory-reviews.tsv" --evidence-root "$here"
grep -q '0 pending, 0 rejected' "$w/out" || { echo 'FAIL: current inventory is not fully adjudicated'; exit 1; }
printf 'PASS: policy-inventory-review\n'
