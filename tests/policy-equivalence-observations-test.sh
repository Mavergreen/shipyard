#!/bin/sh
# platform: host-agnostic
# spec: scripts/build-equivalence.sh -- completed batch observations account for every input pair independently of quiet stdout or a producer success code.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/equivalence-observations.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir -p "$w/repo" "$w/a" "$w/b" "$w/c" "$w/d"
printf 'same\n' > "$w/a/value";cp "$w/a/value" "$w/b/value"
printf 'left\n' > "$w/c/value";printf 'right\n' > "$w/d/value"
printf 'schema\tshipyard-equivalence-inputs/v1\npair\tone\t%s\t%s\npair\ttwo\t%s\t%s\nend\t2\n' "$w/a" "$w/b" "$w/c" "$w/d" > "$w/pairs"
rc=0
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" --pairs "$w/pairs" --observations "$w/observations" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] && [ -f "$w/observations" ] || { echo "FAIL: complete failing comparison lost observations ($rc)";cat "$w/error";exit 1; }
awk -F '\t' '$1=="observation" {n++;if($2=="one" && $3=="pass" && $4==0 && $5==0)one=1;if($2=="two" && $3=="fail" && $4==1 && $5==0)two=1} $1=="summary" {if($2=="fail" && $3==2 && $4==1 && $5==0 && $6==0)summary=1} END{exit !(n==2 && one && two && summary)}' "$w/observations" || { echo 'FAIL: observations lost actual pair outcomes';exit 1; }
input_sha=$(shasum -a 256 < "$w/pairs" | cut -c1-64)
awk -F '\t' -v expected="$input_sha" 'NR==1 {if($1!="schema" || $2!="shipyard-equivalence-observations/v1")bad=1}
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="identity" && $2=="input-frame-sha256" && $3==expected {bound++}
 $1=="end" && $2==5 && NR==7 {complete++}
 END{exit bad || authority!=1 || bound!=1 || complete!=1}' "$w/observations" || { echo 'FAIL: observations lost frame binding or completion';exit 1; }
cp "$w/observations" "$w/saved"
rc=0
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" --pairs "$w/pairs" --observations "$w/observations" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && cmp -s "$w/saved" "$w/observations" || { echo 'FAIL: observations overwrote existing evidence';exit 1; }
rc=0
sh "$here/scripts/build-equivalence.sh" --repo "$w/repo" --pairs "$w/pairs" --observations "$w/a/created" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/a/created" ] || { echo 'FAIL: observation output polluted comparison input';exit 1; }
cp -R "$here/scripts" "$w/trusted"
# spec: scripts/policy/equivalence-observation.sh -- Simulate loss of the second comparison while the driver still reaches success.
awk '/^    compare_pair "\$pair_a" "\$pair_b" "\$pair_id"/ {print "    [ \"$pair_id\" != two ] || continue"} {print}' "$w/trusted/build-equivalence.sh" > "$w/mutant"
cp "$w/mutant" "$w/trusted/build-equivalence.sh"
rc=0
sh "$w/trusted/build-equivalence.sh" --repo "$w/repo" --pairs "$w/pairs" --observations "$w/incomplete" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/incomplete" ] || { echo "FAIL: dropped comparison published observations ($rc)";exit 1; }
printf 'PASS: policy-equivalence-observations\n'
