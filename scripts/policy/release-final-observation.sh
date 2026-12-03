#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-artifact-finalization-test.sh -- bind unchanged unsigned subjects to fresh complete final conformance without signing or publishing.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
mode=${1-};[ $# -gt 0 ] && shift
case "$mode" in produce|verify);;*)exit 2;;esac
root=;plan=;dist=;before=;evidence=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--plan)plan=$2;;--dist)dist=$2;;--before-evidence)before=$2;;--evidence)evidence=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$plan" ] && [ ! -L "$plan" ] && [ -d "$dist" ] && [ -d "$before" ] && [ ! -L "$before" ] && [ -n "$evidence" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
dist=$(CDPATH='' cd "$dist" && pwd -P)
before=$(CDPATH='' cd "$before" && pwd -P)
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path "$dist" "$before" || exit 2
absolute_path() {
 case "$1" in /*)path=$1;;*)path=$PWD/$1;;esac
 parent=$(CDPATH='' cd "$(dirname "$path")" && pwd -P) || return 2
 path=$parent/$(basename "$path")
 for boundary in "$root" "$dist" "$before";do case "$path/" in "$boundary/"*)return 2;;esac;done
}
absolute_path "$evidence" || exit 2;evidence=$path
if [ "$mode" = produce ];then
 [ -z "$out" ] && [ ! -e "$evidence" ] && [ ! -L "$evidence" ] || exit 2
else
 [ -d "$evidence" ] && [ ! -L "$evidence" ] && [ -n "$out" ] || exit 2
 absolute_path "$out" || exit 2;out=$path
 [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
 case "$out/" in "$evidence/"*)exit 2;;esac
fi
evidence_prepare_path "$dist" "$before" "$evidence" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/release-final-observation.XXXXXX")
stage=;lock=;pending=;finished=0
trap 'rc=$?;rm -rf "$w";[ -z "$stage" ] || rm -rf "$stage";[ -z "$lock" ] || rmdir "$lock";[ -z "$pending" ] || rm -f "$pending";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
fail() { printf 'release-final-observation: %s\n' "$1" >&2;exit 2; }
sha() { shasum -a 256 < "$1" > "$w/hash" || exit 2;read -r digest rest < "$w/hash" || exit 2;printf '%s\n' "$digest"; }
cp "$plan" "$w/plan.tsv"
sh "$SELF/release-plan-format.sh" "$w/plan.tsv" || exit 2
# spec: tests/policy-artifact-finalization-test.sh -- validate the original complete final tree before selecting or copying anything.
sh "$SELF/artifact-inventory.sh" --root "$root" --plan "$w/plan.tsv" --dist "$dist" --out "$w/inventory.tsv" || fail 'complete final distribution is required'
sh "$SELF/release-phase-inventory.sh" --root "$root" --plan "$w/plan.tsv" --phase before-sign --out "$w/phase.tsv" || exit 2
sh "$SELF/regular-output-tree.sh" "$before" || exit 2
sh "$SELF/snapshot.sh" --tree --root "$before" --out "$w/before-tree.tsv" || exit 2
mkdir "$w/selected"
awk -F '\t' '$1=="subject" && $6=="selected" {print $4}' "$w/phase.tsv" > "$w/selected-paths"
[ -s "$w/selected-paths" ] || exit 2
while IFS= read -r encoded;do
 asset=$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode) || exit 2
 case "$asset" in ''|/*|..|../*|*/../*|*/..|./*|*/./*|*//*)exit 2;;esac
 mkdir -p "$w/selected/$(dirname "$asset")"
 cp -p "$dist/$asset" "$w/selected/$asset" || exit 2
done < "$w/selected-paths"
sh "$SELF/artifact-observation.sh" verify --phase before-sign --root "$root" --plan "$w/plan.tsv" --dist "$w/selected" --evidence "$before" --out "$w/before-receipt.tsv" || fail 'fresh passing before-sign evidence for unchanged selected bytes is required'
if [ "$mode" = produce ];then
 proposed_lock=$evidence.final-observation-lock
 (umask 077;mkdir "$proposed_lock") || fail 'final evidence output is reserved'
 lock=$proposed_lock
 [ ! -e "$evidence" ] && [ ! -L "$evidence" ] || exit 2
 stage=$(mktemp -d "$evidence.pending.XXXXXX")
 sh "$SELF/artifact-observation.sh" produce --root "$root" --plan "$w/plan.tsv" --dist "$dist" --evidence "$stage/final" || exit "$?"
 cp "$stage/final/observation.tsv" "$w/final-receipt.tsv"
else
 sh "$SELF/regular-output-tree.sh" "$evidence" || exit 2
 for file in plan.tsv phase.tsv inventory.tsv before-tree.tsv before-receipt.tsv final-receipt.tsv observation.tsv;do
  [ -f "$evidence/$file" ] && [ ! -L "$evidence/$file" ] || exit 2
 done
 sh "$SELF/artifact-observation.sh" verify --root "$root" --plan "$w/plan.tsv" --dist "$dist" --evidence "$evidence/final" --out "$w/final-receipt.tsv" || fail 'fresh complete final conformance is required'
fi
sh "$SELF/artifact-inventory.sh" --root "$root" --plan "$w/plan.tsv" --dist "$dist" --expected "$w/inventory.tsv" --out "$w/after-inventory" || exit 2
sh "$SELF/snapshot.sh" --tree --root "$before" --out "$w/after-before" || exit 2
cmp -s "$w/before-tree.tsv" "$w/after-before" || fail 'before-sign evidence changed during final measurement'
printf 'schema\tshipyard-policy/v1\nidentity\tscope\trelease-final-conformance-observation\nidentity\texecution-authority\tnone\n' > "$w/report"
files='plan.tsv phase.tsv inventory.tsv before-tree.tsv before-receipt.tsv final-receipt.tsv'
for file in $files;do printf 'identity\t%s-sha256\t%s\n' "$file" "$(sha "$w/$file")" >> "$w/report";done
printf 'result\trelease-final-conformance\tpass\tcomplete-release-subjects\tfresh-before-and-final-native-conformance\t-\n' >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
if [ "$mode" = produce ];then
 for file in $files;do cp "$w/$file" "$stage/$file";done
 cp "$w/report" "$stage/observation.tsv"
 sh "$SELF/snapshot.sh" --tree --root "$stage" --out "$w/prepared-publication" || exit 2
 [ ! -e "$evidence" ] && [ ! -L "$evidence" ] || exit 2
 mv "$stage" "$evidence";stage=
 sh "$SELF/regular-output-tree.sh" "$evidence" || exit 2
 sh "$SELF/snapshot.sh" --tree --root "$evidence" --out "$w/actual-publication" || exit 2
 cmp -s "$w/prepared-publication" "$w/actual-publication" || fail 'published final evidence differs from prepared tree'
else
 for file in $files;do cmp -s "$w/$file" "$evidence/$file" || fail 'saved finalization context differs';done
 cmp -s "$w/report" "$evidence/observation.tsv" || fail 'saved finalization report differs'
 pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
 ln "$pending" "$out" || exit 2;rm "$pending";pending=
fi
finished=1
