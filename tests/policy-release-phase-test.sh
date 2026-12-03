#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/release-phase-inventory.sh -- phase selection retains all source-owned intent and cannot masquerade as complete measured artifact evidence.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/release-phase-test.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
printf 'feed\tfeed\twidget.xml\t-\nnotes\tnotes\tRELEASE_NOTES.md\t-\n' >> "$r/release-artifacts.tsv"
mkdir "$r/build"
printf '#!/bin/sh\ntouch "%s"\nexit 99\n' "$w/recipe-executed" > "$r/build/build.sh"
git -C "$r" add .
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/context" --out "$w/plan"
sh "$here/scripts/policy/release-inventory.sh" --root "$r" --plan "$w/plan" --out "$w/full"
run() {
 phase=$1;name=$2;expected=$3;rc=0
 sh "$here/scripts/policy/release-phase-inventory.sh" --root "$r" --plan "$w/plan" --phase "$phase" --out "$w/$name" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: phase $name exit $rc expected $expected";cat "$w/error";exit 1; }
 [ ! -s "$w/out" ] || { echo 'FAIL: phase planner wrote stdout';exit 1; }
 [ "$expected" = 0 ] || [ ! -e "$w/$name" ] || { echo 'FAIL: failed phase planning exposed output';exit 1; }
}
run before-sign unsigned 0
shasum -a 256 < "$w/full" > "$w/hash";read -r full_digest rest < "$w/hash"
awk -F '\t' -v full="$full_digest" '
 NR==1 {if($0!="schema\tshipyard-release-phase/v1")bad=1}
 $1=="identity" && $2=="complete-inventory-sha256" {if($3!=full)bad=1;bound++}
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="identity" && $2=="phase" && $3=="before-sign" {phase++}
 $1=="subject" {n++;if(NF!=7)bad=1;if($3=="feed" && $6=="deferred" && $7=="sign")feed++;else if($3=="notes" && $6=="deferred" && $7=="notes")notes++;else if($6=="selected" && $7=="artifact")selected++;else bad=1}
 $1=="end" {if($2!=NR-2)bad=1;done++}
 END{exit bad || bound!=1 || authority!=1 || phase!=1 || n!=4 || feed!=1 || notes!=1 || selected!=2 || done!=1}' "$w/unsigned" || { echo 'FAIL: phase dropped or misclassified declared late assets';exit 1; }
awk -F '\t' 'BEGIN{OFS="\t"} $1=="subject" {print $1,$2,$3,$4,$5}' "$w/unsigned" > "$w/phase-subjects"
awk -F '\t' '$1=="subject" {print}' "$w/full" > "$w/full-subjects"
cmp -s "$w/full-subjects" "$w/phase-subjects" || { echo 'FAIL: phase changed source role/path/target identities';exit 1; }
for mutation in truncated unknown duplicate target;do
 case "$mutation" in
  truncated)sed '$d' "$w/full" > "$w/malformed";;
  unknown)sed 's/source-snapshot-sha256/unknown-binding/' "$w/full" > "$w/malformed";;
  duplicate)awk -F '\t' 'BEGIN{OFS="\t"} $1=="subject" && !row {row=$0} $1=="end" {print row;$2++} {print}' "$w/full" > "$w/malformed";;
  target)awk -F '\t' 'BEGIN{OFS="\t"} $1=="subject" {$5="unknown"} {print}' "$w/full" > "$w/malformed";;
 esac
 rc=0;SHIPYARD_RELEASE_PHASE=before-sign SHIPYARD_COMPLETE_INVENTORY_SHA256="$full_digest" awk -f "$here/scripts/policy/release-phase-inventory.awk" "$w/malformed" > "$w/malformed-result" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -s "$w/malformed-result" ] || { echo "FAIL: malformed $mutation native frame produced a phase request";exit 1; }
done
run final final 0
awk -F '\t' '$1=="subject" {n++;if($6!="selected" || $7!="final-artifacts")bad=1} END{exit bad || n!=4}' "$w/final" || { echo 'FAIL: final selection omitted a source-owned subject';exit 1; }
run unknown unsupported 2
cp "$w/unsigned" "$w/saved"
rc=0;sh "$here/scripts/policy/release-phase-inventory.sh" --root "$r" --plan "$w/plan" --phase final --out "$w/unsigned" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && cmp -s "$w/saved" "$w/unsigned" || { echo 'FAIL: existing request overwritten';exit 1; }
# spec: scripts/policy/artifact-inventory.sh -- even after all files exist, a phase request cannot replace full measured inventory.
mkdir "$w/dist"
awk -F '\t' '$1=="subject" {print $4}' "$w/full" > "$w/paths"
while IFS= read -r asset;do printf 'fixture bytes\n' > "$w/dist/$asset";done < "$w/paths"
sh "$here/scripts/policy/artifact-inventory.sh" --root "$r" --plan "$w/plan" --dist "$w/dist" --out "$w/measured"
rc=0;sh "$here/scripts/policy/artifact-inventory.sh" --root "$r" --plan "$w/plan" --dist "$w/dist" --expected "$w/unsigned" --out "$w/forged-complete" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/forged-complete" ] && grep -q 'saved artifact inventory does not match' "$w/error" || { echo 'FAIL: unsigned request substituted for complete measurement';cat "$w/error";exit 1; }
printf '\nchanged late asset\n' >> "$r/release-artifacts.tsv"
run before-sign stale 2
printf 'feed\tfeed\twidget.xml\t-\nnotes\tnotes\tRELEASE_NOTES.md\t-\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="package" {$3="false"} {print}' "$w/context" > "$w/no-package-context"
rm "$w/plan"
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/no-package-context" --out "$w/plan"
run final late-only-final 0
run before-sign no-selected 2
grep -q 'no selected subjects' "$w/error" || { echo 'FAIL: empty unsigned selection failed for unrelated inputs';cat "$w/error";exit 1; }
cp "$w/plan" "$w/complete-plan";sed '$d' "$w/complete-plan" > "$w/plan"
run final truncated-plan 2
cp "$w/complete-plan" "$w/plan"
rc=0;sh "$here/scripts/policy/release-phase-inventory.sh" --root "$r" --plan "$w/plan" --phase final --out "$r/phase-request" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$r/phase-request" ] || { echo 'FAIL: planning wrote into its bound source';exit 1; }
[ ! -e "$w/recipe-executed" ] || { echo 'FAIL: phase planning executed product recipe';exit 1; }
printf 'PASS: policy-release-phase\n'
