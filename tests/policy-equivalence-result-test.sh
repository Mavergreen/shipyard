#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/equivalence-result.sh -- a consumer validates every expected comparison, aggregates and original process status without executing recorded input paths.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/equivalence-result.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/repo" "$w/a" "$w/b" "$w/c" "$w/d"
printf 'same\n' > "$w/a/value";cp "$w/a/value" "$w/b/value"
printf 'left\n' > "$w/c/value";printf 'right\n' > "$w/d/value"
printf 'schema\tshipyard-equivalence-inputs/v1\npair\tone\t%s\t%s\npair\ttwo\t%s\t%s\nend\t2\n' "$w/a" "$w/b" "$w/c" "$w/d" > "$w/pairs"
rc=0
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" --pairs "$w/pairs" --observations "$w/failing" > "$w/native.out" 2> "$w/native.err" || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: native differing pair returned $rc";exit 1; }
run() {
 name=$1;pairs=$2;observations=$3;status=$4;expected=$5;rc=0
 sh "$here/scripts/policy/equivalence-result.sh" "$pairs" "$observations" "$status" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] && [ ! -s "$w/out" ] || { echo "FAIL: $name result returned $rc expected $expected";cat "$w/error";exit 1; }
}
run genuine-failure "$w/pairs" "$w/failing" 1 1
run false-success "$w/pairs" "$w/failing" 0 2
run reader-error "$w/pairs" "$w/failing" 2 2
awk -F '\t' 'BEGIN{OFS="\t"} $1=="observation" && $2=="two" {$3="pass";$4=0} $1=="summary" {$2="pass";$4=0} {print}' "$w/failing" > "$w/forged-pass"
run cannot-upgrade-status "$w/pairs" "$w/forged-pass" 1 2
awk '$1!="observation" || $2!="two"' "$w/failing" > "$w/dropped"
run dropped-pair "$w/pairs" "$w/dropped" 1 2
awk -F '\t' 'BEGIN{OFS="\t"} $1=="observation" && $2=="two" {$2="unknown"} {print}' "$w/failing" > "$w/unknown"
run unknown-pair "$w/pairs" "$w/unknown" 1 2
awk -F '\t' 'BEGIN{OFS="\t"} $1=="observation" && $2=="two" {$2="one"} {print}' "$w/failing" > "$w/duplicate"
run duplicate-pair "$w/pairs" "$w/duplicate" 1 2
awk -F '\t' 'BEGIN{OFS="\t"} $1=="summary" {$4=2} {print}' "$w/failing" > "$w/count"
run false-aggregate "$w/pairs" "$w/count" 1 2
awk '$1!="end"' "$w/failing" > "$w/truncated"
run truncated "$w/pairs" "$w/truncated" 1 2
cat "$w/failing" > "$w/extra";printf 'identity\tunrecognized\tvalue\n' >> "$w/extra"
run extra-data "$w/pairs" "$w/extra" 1 2
cat "$w/failing" > "$w/nul";printf '\000' >> "$w/nul"
run nul "$w/pairs" "$w/nul" 1 2
cat "$w/pairs" > "$w/stale";printf '\n' >> "$w/stale"
run stale-frame "$w/stale" "$w/failing" 1 2
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="execution-authority" {$3="publish"} {print}' "$w/failing" > "$w/authority"
run unexpected-authority "$w/pairs" "$w/authority" 1 2
awk -F '\t' 'BEGIN{OFS="\t"} $1=="end" {$2=99} {print}' "$w/failing" > "$w/completion"
run wrong-completion "$w/pairs" "$w/completion" 1 2
cp "$w/a/value" "$w/d/value";cp "$w/a/value" "$w/c/value"
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" --pairs "$w/pairs" --observations "$w/passing" > "$w/native.out" 2> "$w/native.err"
printf '# Ingredients\n\n## Conformance deviations\n\n- build-equivalence:value: retained declaration used by no pair\n' > "$w/repo/INGREDIENTS.md"
rc=0
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" --pairs "$w/pairs" --observations "$w/unused" > "$w/native.out" 2> "$w/native.err" || rc=$?
[ "$rc" = 1 ] || { echo 'FAIL: native unused declaration fixture';exit 1; }
run unused-declaration "$w/pairs" "$w/unused" 1 1
printf 'right\n' > "$w/d/value"
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" --pairs "$w/pairs" --observations "$w/excused" > "$w/native.out" 2> "$w/native.err"
run genuine-excused "$w/pairs" "$w/excused" 0 0
# spec: scripts/policy/equivalence-result.sh -- recorded paths are data, without a requirement to open or invoke them.
rm -rf "$w/a" "$w/b" "$w/c" "$w/d"
run genuine-success "$w/pairs" "$w/passing" 0 0
run false-failure "$w/pairs" "$w/passing" 1 2
printf 'PASS: policy-equivalence-result\n'
