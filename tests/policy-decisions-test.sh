#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/decisions.sh -- changed/unclassified local patches require scoped evidence and exits.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-decisions.XXXXXX")"; trap 'rm -rf "$w"' EXIT
r="$w/repo"; policy_fixture "$r"; mkdir "$r/patches"
printf 'Throwaway spike shim\n' > "$r/patches/mavericks.patch"
printf 'Product-specific build experiment\n' > "$r/evidence.txt"
S="$here/scripts/policy/decisions.sh"
fail() { printf 'FAIL: policy-decisions: %s\n' "$*" >&2; exit 1; }
run() {
 want=$1
 rm -f "$w/snapshot" "$w/report"
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
 rc=0; sh "$S" --root "$r" --snapshot "$w/snapshot" --out "$w/report" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$want" ] || fail "exit $rc, want $want: $(cat "$w/out" "$w/err")"
}
run 1
grep -q 'unclassified' "$w/report" || fail 'the refusal must name missing classification, not a source keyword'
digest="$(shasum -a 256 "$r/patches/mavericks.patch" | cut -d' ' -f1)"
printf 'patches/mavericks.patch\t%s\tproduct-specific\tOnly this build needs the adaptation\tevidence.txt\tupstream fixes its build\t-\t-\n' "$digest" > "$r/compatibility-decisions.tsv"
run 0
cp "$r/.gitignore" "$w/ignore-before"
printf '/compatibility-decisions.tsv\n' >> "$r/.gitignore"
run 2
grep -q 'decision input' "$w/report" || fail 'ignored decisions must not escape snapshot provenance'
cp "$w/ignore-before" "$r/.gitignore"
printf 'changed\n' >> "$r/patches/mavericks.patch"
run 1
grep -q 'digest' "$w/report" || fail 'changed code must invalidate its decision'
printf 'Throwaway spike shim\n' > "$r/patches/mavericks.patch"
sed 's/product-specific/temporary-local/' "$r/compatibility-decisions.tsv" > "$w/temporary"
cp "$w/temporary" "$r/compatibility-decisions.tsv"
run 1
grep -q 'exit' "$w/report" || fail 'temporary accommodation needs destination and stable exit task'
printf 'patches/mavericks.patch\t%s\ttemporary-local\tShared work is pending\tevidence.txt\tRecaulk ships the equivalent\tRecaulk\tshared-backfill-task\n' "$digest" > "$r/compatibility-decisions.tsv"
run 0
grep -q 'live task' "$w/report" || fail 'offline validation must not certify live task existence'
rm "$r/evidence.txt"
run 2
cat > "$r/INGREDIENTS.md" <<'DATA'
## Conformance deviations

- no-standalone:prospero: relocation needs a shared fix; exit: shared relocation support
- hidden-recaulk: hidden support keeps symbols out of SDL3 ABI; exit: clang defaults hide static support
DATA
sh "$here/scripts/deviations.sh" "$r" > "$w/deviations"
grep -q '^no-standalone prospero ' "$w/deviations" || fail 'Prospero warranted limitation changed'
grep -q '^hidden-recaulk \* ' "$w/deviations" || fail 'SDL3 warranted linking decision changed'
rc=0; sh "$here/scripts/policy-check.sh" --root "$r" > "$w/check" || rc=$?
[ "$rc" = 2 ] && grep -q local-compat-decision "$w/check" || fail 'the shared entry point must enforce unavailable compatibility evidence'
printf 'PASS: policy-decisions\n'
