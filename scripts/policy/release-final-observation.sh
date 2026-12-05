#!/bin/sh
# platform: host-agnostic
#   usage: release-final-observation.sh produce|bundle --root ROOT --plan PLAN --dist DIST --before-evidence BEFORE --evidence NEW_DIR
#          release-final-observation.sh verify --root ROOT --plan PLAN --dist DIST --before-evidence BEFORE --evidence FINAL --out NEW_REPORT
# spec: tests/policy-artifact-finalization-test.sh -- bind unchanged unsigned subjects to fresh complete final conformance without signing or publishing.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
mode=${1-};[ $# -gt 0 ] && shift
case "$mode" in produce|verify|bundle);;*)exit 2;;esac
root=;plan=;dist=;before=;evidence=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--plan)plan=$2;;--dist)dist=$2;;--before-evidence)before=$2;;--evidence)evidence=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
if [ "$mode" = bundle ];then
 trim_directory() {
  while [ "$1" != / ] && [ "$1" != "${1%/}" ];do set -- "${1%/}";done
  printf '%s' "$1"
 }
 root=$(trim_directory "$root");dist=$(trim_directory "$dist");before=$(trim_directory "$before")
 if [ -L "$root" ] || [ -L "$dist" ] || [ -L "$before" ];then
  printf '%s\n' 'release-final-observation: bundle input roots cannot be links' >&2;exit 2
 fi
fi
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
if [ "$mode" != verify ];then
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
# spec: .github/workflows/publish-release.yml -- the publisher consumes a flat v8 distribution and an isolated replay bundle.
single_link_files() {
 find "$1" -type f ! -links 1 -print > "$w/linked" && [ ! -s "$w/linked" ]
}
flat_regular_tree() {
 sh "$SELF/regular-output-tree.sh" "$1" &&
 find "$1" -type d -print > "$w/directories" &&
 printf '%s\n' "$1" > "$w/directory" &&
 cmp -s "$w/directory" "$w/directories" &&
 single_link_files "$1"
}
upload_dist() {
 flat_regular_tree "$dist" || fail 'distribution must be a flat regular tree without links'
 find "$dist" \( -type d ! -perm 0755 -o -type f ! -perm 0644 \) -print > "$w/bad-modes" || exit 2
 [ ! -s "$w/bad-modes" ] || fail 'distribution must use mode 0755 for directories and 0644 for files'
}
normalize_upload_modes() {
 find "$1" -type d -exec chmod 0755 {} + &&
 find "$1" -type f -exec chmod 0644 {} +
}
open_stage() {
 proposed_lock=$evidence.final-observation-lock
 (umask 077;mkdir "$proposed_lock") || fail 'final evidence output is reserved'
 lock=$proposed_lock
 [ ! -e "$evidence" ] && [ ! -L "$evidence" ] || exit 2
 stage=$(mktemp -d "$evidence.pending.XXXXXX")
}
if [ "$mode" = bundle ];then
 upload_dist
 flat_regular_tree "$before" || fail 'before-sign evidence must be a flat regular tree without links'
 single_link_files "$plan" || fail 'release plan cannot be a linked file'
fi
cp "$plan" "$w/plan.tsv"
sh "$SELF/release-plan-format.sh" "$w/plan.tsv" || exit 2
# spec: tests/policy-artifact-finalization-test.sh -- validate the original complete final tree before selecting or copying anything.
sh "$SELF/artifact-inventory.sh" --root "$root" --plan "$w/plan.tsv" --dist "$dist" --out "$w/inventory.tsv" || fail 'complete final distribution is required'
if [ "$mode" = bundle ];then
 notes=$(awk -F '\t' '$1=="artifact" && $3=="notes" {name=$4;n++} END{if(n!=1 || name~/^\./)exit 2;print name}' "$w/inventory.tsv") ||
  fail 'a single uploadable release body is required'
 sh "$SELF/../release-assets.sh" "$dist" "$notes" > "$w/publisher-assets" || fail 'distribution does not contain publishable assets'
 SHIPYARD_BUNDLE_DIST=$dist awk -F '\t' '$1=="artifact" && $3!="notes" {print ENVIRON["SHIPYARD_BUNDLE_DIST"] "/" $4}' "$w/inventory.tsv" > "$w/planned-assets"
 LC_ALL=C sort "$w/publisher-assets" > "$w/publisher-assets-sorted"
 LC_ALL=C sort "$w/planned-assets" > "$w/planned-assets-sorted"
 cmp -s "$w/publisher-assets-sorted" "$w/planned-assets-sorted" || fail 'distribution does not match the publisher upload inventory'
fi
sh "$SELF/release-phase-inventory.sh" --root "$root" --plan "$w/plan.tsv" --phase before-sign --out "$w/phase.tsv" || exit 2
sh "$SELF/regular-output-tree.sh" "$before" || exit 2
before_snapshot=$w/before-tree.tsv
sh "$SELF/snapshot.sh" --tree --root "$before" --out "$before_snapshot" || exit 2
if [ "$mode" = bundle ];then
 awk -F '\t' '
  BEGIN {
   n=split("consumer.log facts.txt inventory.tsv observation.tsv phase-request.tsv plan.tsv producer.log readers.tsv", files," ")
   for(i=1;i<=n;i++)expected[files[i]]=1
  }
  $1=="subject" {if($3!="file" || !($2 in expected) || seen[$2]++)bad=1}
  END{for(name in expected)if(!seen[name])bad=1;exit bad ? 2 : 0}
 ' "$before_snapshot" || fail 'before-sign evidence has an unexpected file layout'
fi
mkdir "$w/selected"
awk -F '\t' '$1=="subject" && $6=="selected" {print $4}' "$w/phase.tsv" > "$w/selected-paths"
[ -s "$w/selected-paths" ] || exit 2
while IFS= read -r encoded;do
 asset=$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode) || exit 2
 case "$asset" in ''|/*|..|../*|*/../*|*/..|./*|*/./*|*//*)exit 2;;esac
 mkdir -p "$w/selected/$(dirname "$asset")"
 cp -p "$dist/$asset" "$w/selected/$asset" || exit 2
done < "$w/selected-paths"
verified_before=$before
if [ "$mode" = bundle ];then
 open_stage
 receipt_dir=$stage/final
 verified_before=$stage/before
 mkdir "$receipt_dir" "$verified_before"
 cp "$w/plan.tsv" "$stage/plan.tsv"
 cp -pR "$before/." "$verified_before/"
 flat_regular_tree "$verified_before" || exit 2
 sh "$SELF/snapshot.sh" --tree --root "$verified_before" --out "$w/before-copy" || exit 2
 cmp -s "$before_snapshot" "$w/before-copy" || fail 'before-sign evidence changed while copying'
fi
sh "$SELF/artifact-observation.sh" verify --phase before-sign --root "$root" --plan "$w/plan.tsv" --dist "$w/selected" --evidence "$verified_before" --out "$w/before-receipt.tsv" || fail 'fresh passing before-sign evidence for unchanged selected bytes is required'
if [ "$mode" != verify ];then
 if [ "$mode" = produce ];then
  open_stage
  receipt_dir=$stage
 else
  flat_regular_tree "$verified_before" || fail 'staged before-sign evidence types changed during verification'
  sh "$SELF/snapshot.sh" --tree --root "$verified_before" --out "$w/before-verified" || exit 2
  cmp -s "$before_snapshot" "$w/before-verified" || fail 'staged before-sign evidence changed during verification'
  mv "$before_snapshot" "$w/before-original"
  before_snapshot=$w/before-original
  normalize_upload_modes "$verified_before" || exit 2
  sh "$SELF/snapshot.sh" --tree --root "$verified_before" --out "$w/before-tree.tsv" || exit 2
 fi
 sh "$SELF/artifact-observation.sh" produce --root "$root" --plan "$w/plan.tsv" --dist "$dist" --evidence "$receipt_dir/final" || exit "$?"
 cp "$receipt_dir/final/observation.tsv" "$w/final-receipt.tsv"
else
 sh "$SELF/regular-output-tree.sh" "$evidence" || exit 2
 for file in plan.tsv phase.tsv inventory.tsv before-tree.tsv before-receipt.tsv final-receipt.tsv observation.tsv;do
  [ -f "$evidence/$file" ] && [ ! -L "$evidence/$file" ] || exit 2
 done
 sh "$SELF/artifact-observation.sh" verify --root "$root" --plan "$w/plan.tsv" --dist "$dist" --evidence "$evidence/final" --out "$w/final-receipt.tsv" || fail 'fresh complete final conformance is required'
fi
sh "$SELF/artifact-inventory.sh" --root "$root" --plan "$w/plan.tsv" --dist "$dist" --expected "$w/inventory.tsv" --out "$w/after-inventory" || exit 2
sh "$SELF/snapshot.sh" --tree --root "$before" --out "$w/after-before" || exit 2
cmp -s "$before_snapshot" "$w/after-before" || fail 'before-sign evidence changed during final measurement'
if [ "$mode" = bundle ];then
 upload_dist
 flat_regular_tree "$before" || fail 'before-sign input types changed during final measurement'
 [ -f "$plan" ] && [ ! -L "$plan" ] && single_link_files "$plan" && cmp -s "$plan" "$w/plan.tsv" ||
  fail 'release plan changed during final measurement'
 sh "$SELF/snapshot.sh" --tree --root "$stage/before" --out "$w/after-bundled-before" || exit 2
 cmp -s "$w/before-tree.tsv" "$w/after-bundled-before" || fail 'staged before-sign evidence changed during final measurement'
fi
printf 'schema\tshipyard-policy/v1\nidentity\tscope\trelease-final-conformance-observation\nidentity\texecution-authority\tnone\n' > "$w/report"
files='plan.tsv phase.tsv inventory.tsv before-tree.tsv before-receipt.tsv final-receipt.tsv'
for file in $files;do printf 'identity\t%s-sha256\t%s\n' "$file" "$(sha "$w/$file")" >> "$w/report";done
printf 'result\trelease-final-conformance\tpass\tcomplete-release-subjects\tfresh-before-and-final-native-conformance\t-\n' >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
if [ "$mode" != verify ];then
 for file in $files;do cp "$w/$file" "$receipt_dir/$file";done
 cp "$w/report" "$receipt_dir/observation.tsv"
 if [ "$mode" = bundle ];then
  normalize_upload_modes "$stage" || exit 2
  sh "$SELF/regular-output-tree.sh" "$stage" && single_link_files "$stage" || exit 2
 fi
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
