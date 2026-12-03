#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/equivalence-observation.sh -- every source-planned package/archive pair needs fresh conformance inputs and an actual comparison; identical packages cannot hide a changed standalone tree.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
phase=${SHIPYARD_TEST_ANALYSIS_PHASE:-final}
case "$phase" in final|before-sign);;*)exit 2;;esac
phase_command() {
 if [ "$phase" = final ];then "$@";else "$@" --phase "$phase";fi
}
w=$(mktemp -d "${TMPDIR:-/tmp}/equivalence-artifact.XXXXXX")
trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
sed 's/widget/sdl3/g' "$w/context" > "$w/sdl3-context"
printf 'package\tpackage\tsdl3-{version}.pkg\tx86_64\nstandalone\tstandalone\tsdl3-{version}-macos-x86_64.tar.gz\tx86_64\n' > "$r/release-artifacts.tsv"
if [ "$phase" = before-sign ];then
 printf 'feed\tfeed\tsdl3.xml\t-\nnotes\tnotes\tRELEASE_NOTES.md\t-\n' >> "$r/release-artifacts.tsv"
fi
mkdir -p "$w/payload/usr/local/mavergreen/sdl3/share/doc" "$w/left" "$w/right"
printf 'original standalone content\n' > "$w/payload/usr/local/mavergreen/sdl3/share/doc/README"
sh "$here/scripts/stage_product.sh" --stage "$w/payload" --product sdl3 --name SDL3 --version 1.2-mavericks.1 --scripts-out "$w/install-scripts" > "$w/staging.log" 2>&1
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/payload" --identifier dev.mavergreen.sdl3 --version 1.2-mavericks.1 --install-location / --scripts "$w/install-scripts" --out "$w/component.pkg" > "$w/package.log" 2>&1
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/set_install_floor.sh" --identifier dev.mavergreen.sdl3 --title SDL3 --component "$w/component.pkg" --out "$w/left/sdl3-1.2-mavericks.1.pkg" --host-arch x86_64 >> "$w/package.log" 2>&1
archive() {
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/stage_standalone.sh" "$w/payload" sdl3 1.2-mavericks.1 x86_64 "$1/sdl3-1.2-mavericks.1-macos-x86_64.tar.gz" > "$w/standalone.log" 2>&1
}
archive "$w/left"
cp -pR "$w/left/." "$w/right"
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/sdl3-context" --out "$w/plan"
conformance() {
 phase_command sh "$here/scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/$1" --evidence "$w/$2" > "$w/out" 2> "$w/error" || { cat "$w/error";echo 'FAIL: prerequisite conformance fixture';exit 1; }
}
conformance left left-evidence
conformance right right-evidence
rc=0
phase_command sh "$here/scripts/policy/compatibility-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/left" --artifact-evidence "$w/left-evidence" --evidence "$w/packed-compatibility" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/packed-compatibility" ] && [ ! -s "$w/out" ] && grep -q 'no native compatibility subjects were discovered' "$w/error" || { echo 'FAIL: data-only packed set did not refuse empty native compatibility';cat "$w/error";exit 1; }
run() {
 mode=$1;name=$2;expected=$3;rc=0;shift 3
 phase_command sh "$here/scripts/policy/equivalence-observation.sh" "$mode" --root "$r" --plan "$w/plan" --left "$w/left" --right "$w/right" --left-evidence "$w/left-evidence" --right-evidence "$w/$right_evidence" --evidence "$w/$name" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $mode $name returned $rc expected $expected";cat "$w/error";exit 1; }
}
right_evidence=right-evidence
saved_phase=$phase;phase=unknown
run produce unknown-phase 2
[ ! -e "$w/unknown-phase" ] || { echo 'FAIL: unknown phase created evidence';exit 1; }
phase=$saved_phase
run produce same 0
run verify same 0 --out "$w/same-verified"
rule_id=artifact-equivalence
[ "$phase" != before-sign ] || rule_id=$rule_id-before-sign
awk -F '\t' -v rule="$rule_id" '$1=="identity" && $2=="scope" && $3==rule "-observation" {scope=1} $1=="identity" && $2=="execution-authority" && $3=="none" {authority=1} $1=="result" && $2==rule && $3=="pass" {pass=1} END{exit !(scope && authority && pass)}' "$w/same-verified" || { echo 'FAIL: equivalence scope/authority';exit 1; }
awk -F '\t' '$1=="pair" {n++;if($2=="package")package=1;if($2=="standalone")archive=1} END{exit !(n==2 && package && archive)}' "$w/same/inputs.tsv" || { echo 'FAIL: complete source roles were not compared';exit 1; }
if [ "$phase" = before-sign ];then
 saved_phase=$phase;phase=final
 run verify same 2 --out "$w/wrong-phase"
 [ ! -e "$w/wrong-phase" ] || { echo 'FAIL: unsigned analysis verified as final';exit 1; }
 phase=$saved_phase
fi
printf 'different standalone content\n' > "$w/payload/usr/local/mavergreen/sdl3/share/doc/README"
archive "$w/right"
run verify same 2 --out "$w/stale-report"
[ ! -e "$w/stale-report" ] || { echo 'FAIL: stale artifact proof published report';exit 1; }
conformance right changed-right-evidence;right_evidence=changed-right-evidence
run produce different 1
run verify different 1 --out "$w/different-verified"
awk -F '\t' '$1=="observation" && $2=="package" && $3=="pass" {p=1} $1=="observation" && $2=="standalone" && $3=="fail" {a=1} END{exit !(p && a)}' "$w/different/native.tsv" || { echo 'FAIL: identical package hid a differing archive';exit 1; }
cp "$w/different/native.tsv" "$w/native.saved"
awk '$1!="observation" || $2!="standalone"' "$w/native.saved" > "$w/different/native.tsv"
run verify different 2 --out "$w/dropped-report"
[ ! -e "$w/dropped-report" ] || { echo 'FAIL: dropped pair published report';exit 1; }
cp "$w/native.saved" "$w/different/native.tsv"
printf 'unexpected\n' > "$w/right/extra"
run produce unplanned 2
[ ! -e "$w/unplanned" ] || { echo 'FAIL: invalid prerequisites started equivalence evidence';exit 1; }
printf 'PASS: policy-equivalence-artifact\n'
