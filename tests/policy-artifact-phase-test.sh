#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/artifact-inventory.sh -- unsigned measurement binds selected bytes and complete deferred intent without weakening the default complete-release inventory.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-phase-test.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
printf 'feed\tfeed\twidget.xml\t-\nnotes\tnotes\tRELEASE_NOTES.md\t-\n' >> "$r/release-artifacts.tsv"
git -C "$r" add .
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/context" --out "$w/plan"
mkdir "$w/dist"
printf 'unsigned package bytes\n' > "$w/dist/widget-1.2-mavericks.1.pkg"
printf 'unsigned program bytes\n' > "$w/dist/widget-1.2-mavericks.1"
run() {
 name=$1;expected=$2;shift 2;rc=0
 sh "$here/scripts/policy/artifact-inventory.sh" --root "$r" --plan "$w/plan" --dist "$w/dist" --out "$w/$name" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: artifact phase $name exit $rc expected $expected";cat "$w/error";exit 1; }
 [ ! -s "$w/out" ] || { echo 'FAIL: inventory wrote stdout';exit 1; }
 [ "$expected" = 0 ] || [ ! -e "$w/$name" ] || { echo 'FAIL: incomplete phase measurement retained output';exit 1; }
}
run unsigned 0 --phase before-sign
awk -F '\t' 'NR==1 && $2=="shipyard-artifact-inventory-before-sign/v1" {schema=1} $1=="identity" {v[$2]=$3} $1=="artifact" {n++;if($3~/^(feed|notes)$/ || length($7)!=64)bad=1} END{exit bad || !schema || n!=2 || v["phase"]!="before-sign" || v["execution-authority"]!="none" || length(v["complete-inventory-sha256"])!=64}' "$w/unsigned" || { echo 'FAIL: unsigned scope lost complete intent or claimed final evidence';exit 1; }
run rechecked 0 --phase before-sign --expected "$w/unsigned"
run missing-final 2
run unsupported 2 --phase unknown
printf 'changed bytes\n' >> "$w/dist/widget-1.2-mavericks.1"
run changed 2 --phase before-sign --expected "$w/unsigned"
grep -q 'saved artifact inventory does not match' "$w/error" || { echo 'FAIL: changed selected bytes failed for unrelated reason';cat "$w/error";exit 1; }
printf 'unsigned program bytes\n' > "$w/dist/widget-1.2-mavericks.1"
printf 'final feed\n' > "$w/dist/widget.xml"
printf 'final notes\n' > "$w/dist/RELEASE_NOTES.md"
run extra-late 2 --phase before-sign
run complete 0
awk -F '\t' 'NR==1 && $2=="shipyard-artifact-inventory/v1" {schema=1} $1=="artifact" {n++} END{exit !schema || n!=4}' "$w/complete" || { echo 'FAIL: default full inventory changed scope';exit 1; }
run explicit-complete 0 --phase final
cmp -s "$w/complete" "$w/explicit-complete" || { echo 'FAIL: explicit final mode changed default bytes';exit 1; }
run partial-as-complete 2 --expected "$w/unsigned"
grep -q 'saved artifact inventory does not match' "$w/error" || { echo 'FAIL: cross-phase rejection failed for unrelated reason';cat "$w/error";exit 1; }
printf 'PASS: policy-artifact-phase\n'
