#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/artifact-observation.sh -- saved fact fields and rewritten hashes cannot replace fresh native artifact measurements.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
phase=${SHIPYARD_TEST_ARTIFACT_PHASE:-final}
case "$phase" in final|before-sign);;*)exit 2;;esac
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-replay.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
printf 'program\tprogram\twidget-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="package" {$3="false"} {print}' "$w/context" > "$w/no-package"
mkdir "$w/dist"
cl=$(sh "$scripts/fetch_clang22.sh" "$scripts/../components/clang22")
LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;NM=$cl/bin/llvm-nm;AR=$cl/bin/llvm-ar;STRINGS=$cl/bin/llvm-strings
export LIPO OTOOL NM AR STRINGS
printf 'int main(void){return 99;}\n' > "$w/main.c"
"$cl/bin/clang" --no-default-config -w -nostdlib -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-e,_main -Wl,-platform_version,macos,10.10,10.9 "$w/main.c" -o "$w/dist/widget-1.2-mavericks.1"
sh "$scripts/release-plan.sh" --root "$r" --context "$w/no-package" --out "$w/plan"
rc=0
sh "$scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/evidence" --phase "$phase" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: real incompatible artifact returned $rc expected 1";cat "$w/error";exit 1; }
awk '$1=="macho" && $6=="10.10" {found=1} END{exit !found}' "$w/evidence/facts.txt" || { echo 'FAIL: fixture did not measure real 10.10 floor';exit 1; }
cp "$w/evidence/facts.txt" "$w/original-facts"
awk 'BEGIN{OFS=" "} $1=="macho" {$6="10.9"} {print}' "$w/original-facts" > "$w/evidence/facts.txt"
set -- "$scripts/check-artifact-conformance.sh"
if [ "$phase" = before-sign ];then set -- "$@" --before-sign-request "$w/evidence/phase-request.tsv" --inventory "$w/evidence/inventory.tsv";fi
GITHUB_REPOSITORY=Mavergreen/widget sh "$@" < "$w/evidence/facts.txt" > "$w/evidence/consumer.log" 2>&1 || { echo 'FAIL: forged fields did not satisfy the real consumer';exit 1; }
shasum -a 256 < "$w/evidence/facts.txt" > "$w/hash";read -r facts_sha rest < "$w/hash"
shasum -a 256 < "$w/evidence/consumer.log" > "$w/hash";read -r consumer_sha rest < "$w/hash"
awk -F '\t' -v facts="$facts_sha" -v consumer="$consumer_sha" 'BEGIN{OFS="\t"} $1=="identity" && $2=="consumer-status" {$3=0} $1=="identity" && $2=="facts-sha256" {$3=facts} $1=="identity" && $2=="consumer-log-sha256" {$3=consumer} $1=="result" && ($2=="artifact-conformance" || $2=="artifact-conformance-before-sign") {$3="pass"} {print}' "$w/evidence/observation.tsv" > "$w/forged-report"
cp "$w/forged-report" "$w/evidence/observation.tsv"
sh "$scripts/policy/format.sh" validate "$w/evidence/observation.tsv"
rc=0
sh "$scripts/policy/artifact-observation.sh" verify --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/evidence" --out "$w/verified" --phase "$phase" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/verified" ] || { echo "FAIL: forged artifact facts verified (exit $rc)";cat "$w/error";exit 1; }
grep -q 'fresh native artifact facts differ from the saved observation' "$w/error" || { echo 'FAIL: forgery was refused for an unrelated precondition';cat "$w/error";exit 1; }
printf 'PASS: policy-artifact-replay\n'
