#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-equivalence-artifact-test.sh -- static native comparisons account for every source-planned comparable role, with both full conformance receipts and fresh source/artifact/reader bindings.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
scripts=$(CDPATH='' cd "$SELF/.." && pwd -P)
mode=${1-};[ $# -gt 0 ] && shift
case "$mode" in produce|verify);;*)exit 2;;esac
root=;plan=;left=;right=;left_evidence=;right_evidence=;evidence=;out=;phase=final
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--plan)plan=$2;;--left)left=$2;;--right)right=$2;;--left-evidence)left_evidence=$2;;--right-evidence)right_evidence=$2;;--evidence)evidence=$2;;--out)out=$2;;--phase)phase=$2;;*)exit 2;;esac
 shift 2
done
case "$phase" in before-sign|final);;*)exit 2;;esac
[ -d "$root" ] && [ -f "$plan" ] && [ ! -L "$plan" ] && [ -d "$left" ] && [ -d "$right" ] && [ -n "$evidence" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
left=$(CDPATH='' cd "$left" && pwd -P);right=$(CDPATH='' cd "$right" && pwd -P)
for directory in "$left_evidence" "$right_evidence";do [ -d "$directory" ] && [ ! -L "$directory" ] || exit 2;done
left_evidence=$(CDPATH='' cd "$left_evidence" && pwd -P);right_evidence=$(CDPATH='' cd "$right_evidence" && pwd -P)
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path "$left" "$right" "$left_evidence" "$right_evidence" || exit 2
absolute_new() {
 case "$1" in /*)new_path=$1;;*)new_path=$PWD/$1;;esac
 new_parent=$(CDPATH='' cd "$(dirname "$new_path")" && pwd -P) || return 2
 new_path=$new_parent/$(basename "$new_path")
 for boundary in "$root" "$left" "$right" "$left_evidence" "$right_evidence";do case "$new_path/" in "$boundary/"*)return 2;;esac;done
}
absolute_new "$evidence" || exit 2;evidence=$new_path
if [ "$mode" = produce ];then
 [ -z "$out" ] && [ ! -e "$evidence" ] && [ ! -L "$evidence" ] || exit 2
else
 [ -d "$evidence" ] && [ ! -L "$evidence" ] && [ -n "$out" ] || exit 2
 absolute_new "$out" || exit 2;out=$new_path
 [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
 case "$out/" in "$evidence/"*)exit 2;;esac
fi
w=$(mktemp -d "${TMPDIR:-/tmp}/equivalence-observation.XXXXXX");pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
mkdir "$w/home" "$w/tmp"
fail() { printf 'equivalence-observation: %s\n' "$1" >&2;exit 2; }
sha() { shasum -a 256 < "$1" > "$w/hash" || exit 2;read -r digest rest < "$w/hash" || exit 2;printf '%s\n' "$digest"; }
cp "$plan" "$w/plan.tsv"
sh "$SELF/release-plan-format.sh" "$w/plan.tsv" || exit 2
host_home=${HOME:-$w/home}
case "$host_home/" in "$root/"*)host_home=$w/home;;esac
stevedore=$(env -i PATH="$trusted_path" LC_ALL=C HOME="$host_home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 sh "$scripts/fetch_stevedore.sh") || exit 2
sh "$SELF/artifact-readers.sh" --root "$root" --artifact-root "$left" --stevedore "$stevedore" --out "$w/readers" || exit 2
sh "$SELF/artifact-readers.sh" --root "$root" --artifact-root "$right" --stevedore "$stevedore" --out "$w/right-readers" || exit 2
cmp -s "$w/readers/profile.tsv" "$w/right-readers/profile.tsv" || exit 2
. "$SELF/artifact-reader-environment.sh"
artifact_reader_environment "$w/readers" || exit 2
native() {
 env -i PATH="$trusted_path" LC_ALL=C LANG=C TZ=UTC HOME="$w/home" TMPDIR="$w/tmp/" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 STEVEDORE="$stevedore" NM="$NM" LIPO="$LIPO" OTOOL="$OTOOL" AR="$AR" STRINGS="$STRINGS" sh "$@" < /dev/null
}
tab=$(printf '\t')
for side in left right;do
 case "$side" in left)dist=$left;prerequisite=$left_evidence;;right)dist=$right;prerequisite=$right_evidence;;esac
 sh "$SELF/regular-output-tree.sh" "$prerequisite" || exit 2
 sh "$SELF/snapshot.sh" --tree --root "$prerequisite" --out "$w/$side-prerequisite-snapshot" || exit 2
 sh "$SELF/artifact-observation.sh" verify --phase "$phase" --root "$root" --plan "$w/plan.tsv" --dist "$dist" --evidence "$prerequisite" --out "$w/$side-conformance.tsv" || fail 'both distributions need fresh passing conformance observations'
 cmp -s "$w/readers/profile.tsv" "$prerequisite/readers.tsv" || fail 'prerequisite reader context differs'
 cp "$prerequisite/inventory.tsv" "$w/$side-inventory.tsv"
 mkdir "$w/$side"
 cp -pR "$dist/." "$w/$side/" || exit 2
 sh "$SELF/artifact-inventory.sh" --phase "$phase" --root "$root" --plan "$w/plan.tsv" --dist "$w/$side" --expected "$w/$side-inventory.tsv" --out "$w/$side-frozen" || fail 'distribution changed while freezing inputs'
done
awk -F '\t' '$1=="artifact" && $3~/^(package|standalone|program)$/ {print $2 "\t" $3 "\t" $4 "\t" $5} END{if(NR==0)exit 2}' "$w/left-inventory.tsv" > "$w/roles"
[ -s "$w/roles" ] || fail 'no source-planned comparable artifact roles'
: > "$w/layout"
printf 'schema\tshipyard-equivalence-inputs/v1\n' > "$w/pairs.tsv"
pair_count=0
while IFS="$tab" read -r role kind asset target;do
 for side in left right;do
  input=$w/$side/$asset
  case "$kind" in
   package);;
   program)
    mkdir "$w/$side-program-$role"
    cp -p "$input" "$w/$side-program-$role/$asset" || exit 2
    input=$w/$side-program-$role;;
   standalone)
    package_asset=$(awk -F '\t' -v target="$target" '$1=="artifact" && $3=="package" && $5==target {n++;p=$4} END{if(n!=1)exit 2;print p}' "$w/$side-inventory.tsv") || fail 'standalone manifest requires a unique package with the same declared target'
    native "$scripts/pkg_read.sh" manifest "$w/$side/$package_asset" "$w/$side-$role.plist" > "$w/$side-$role-manifest.log" 2>&1 || fail 'package manifest is unavailable'
    native "$scripts/check-standalone-archive.sh" --repo "$root" --plist "$w/$side-$role.plist" --defer-unused --extract-out "$w/$side-tree-$role" "$input" > "$w/$side-$role-extraction.log" 2>&1 || fail 'standalone extraction did not validate'
    input=$w/$side-tree-$role;;
  esac
  case "$side" in left)pair_left=$input;;right)pair_right=$input;;esac
 done
 printf '%s\t%s\t%s\t%s\t%s\n' "$role" "$kind" "$asset" "$pair_left" "$pair_right" >> "$w/layout"
 printf 'pair\t%s\t' "$role" >> "$w/pairs.tsv"
 printf '%s' "$pair_left" | sh "$SELF/format.sh" encode >> "$w/pairs.tsv";printf '\t' >> "$w/pairs.tsv"
 printf '%s' "$pair_right" | sh "$SELF/format.sh" encode >> "$w/pairs.tsv";printf '\n' >> "$w/pairs.tsv"
 pair_count=$((pair_count+1))
done < "$w/roles"
printf 'end\t%s\n' "$pair_count" >> "$w/pairs.tsv"
. "$scripts/lib/tree-entries.sh"
bind_inputs() {
 binding_out=$1
 printf 'schema\tshipyard-equivalence-bindings/v1\n' > "$binding_out"
 while IFS="$tab" read -r role kind asset pair_left pair_right;do
  left_tree=-;right_tree=-
  if [ "$kind" != package ];then
   for side in left right;do
    case "$side" in left)input=$pair_left;;right)input=$pair_right;;esac
    shipyard_assert_known_tree_entries "$input" "$w/tree-entries" || exit 2
    rm -f "$w/tree-snapshot"
    sh "$SELF/snapshot.sh" --tree --root "$input" --out "$w/tree-snapshot" || exit 2
    case "$side" in left)left_tree=$(sha "$w/tree-snapshot");;right)right_tree=$(sha "$w/tree-snapshot");;esac
   done
  fi
  left_asset=$(sha "$w/left/$asset");right_asset=$(sha "$w/right/$asset")
  printf 'pair\t%s\t%s\t%s\t%s\t%s\t%s\n' "$role" "$kind" "$left_asset" "$right_asset" "$left_tree" "$right_tree" >> "$binding_out"
 done < "$w/layout"
 printf 'end\t%s\n' "$pair_count" >> "$binding_out"
}
bind_inputs "$w/inputs.tsv"
if [ "$mode" = produce ];then
 mkdir -m 700 "$evidence"
 for file in plan.tsv left-inventory.tsv right-inventory.tsv left-conformance.tsv right-conformance.tsv inputs.tsv pairs.tsv;do cp "$w/$file" "$evidence/$file";done
 cp "$w/readers/profile.tsv" "$evidence/readers.tsv"
 producer_status=0
 native "$scripts/build-equivalence.sh" --repo "$root" --pairs "$w/pairs.tsv" --observations "$evidence/native.tsv" > "$evidence/stdout.log" 2> "$evidence/stderr.log" || producer_status=$?
else
 for file in plan.tsv left-inventory.tsv right-inventory.tsv left-conformance.tsv right-conformance.tsv inputs.tsv pairs.tsv readers.tsv native.tsv stdout.log stderr.log observation.tsv;do [ -f "$evidence/$file" ] && [ ! -L "$evidence/$file" ] || exit 2;done
 for file in plan.tsv left-inventory.tsv right-inventory.tsv left-conformance.tsv right-conformance.tsv inputs.tsv;do cmp -s "$w/$file" "$evidence/$file" || fail 'saved comparison inputs changed';done
 cmp -s "$w/readers/profile.tsv" "$evidence/readers.tsv" || exit 2
 sh "$SELF/format.sh" validate "$evidence/observation.tsv" || exit 2
 producer_status=$(awk -F '\t' '$1=="identity" && $2=="producer-status" {print $3}' "$evidence/observation.tsv")
fi
case "$producer_status" in 0|1);;*)fail 'native comparison did not complete';;esac
result_status=0
sh "$SELF/equivalence-result.sh" "$evidence/pairs.tsv" "$evidence/native.tsv" "$producer_status" || result_status=$?
[ "$result_status" = "$producer_status" ] || fail 'native observations disagree with completed comparisons'
if [ "$mode" = verify ];then
 replay_status=0
 native "$scripts/build-equivalence.sh" --repo "$root" --pairs "$w/pairs.tsv" --observations "$w/replay.tsv" > "$w/replay.out" 2> "$w/replay.err" || replay_status=$?
 [ "$replay_status" = "$producer_status" ] || fail 'fresh static comparison changed outcome'
 sh "$SELF/equivalence-result.sh" "$w/pairs.tsv" "$w/replay.tsv" "$replay_status" || [ "$?" = 1 ] || exit 2
 for source in "$evidence/native.tsv" "$w/replay.tsv";do
  awk -F '\t' '$1!="identity" || $2!="input-frame-sha256"' "$source" > "$w/normalized"
  case "$source" in "$evidence/native.tsv")cp "$w/normalized" "$w/original-normalized";;*)cmp -s "$w/original-normalized" "$w/normalized" || fail 'fresh comparison observations differ';;esac
 done
fi
bind_inputs "$w/inputs-after"
cmp -s "$w/inputs.tsv" "$w/inputs-after" || fail 'comparison input trees changed during measurement'
for side in left right;do
 case "$side" in left)dist=$left;prerequisite=$left_evidence;;right)dist=$right;prerequisite=$right_evidence;;esac
 sh "$SELF/artifact-inventory.sh" --phase "$phase" --root "$root" --plan "$w/plan.tsv" --dist "$dist" --expected "$w/$side-inventory.tsv" --out "$w/$side-after" || exit 2
 sh "$SELF/artifact-inventory.sh" --phase "$phase" --root "$root" --plan "$w/plan.tsv" --dist "$w/$side" --expected "$w/$side-inventory.tsv" --out "$w/$side-frozen-after" || exit 2
 sh "$SELF/regular-output-tree.sh" "$prerequisite" || exit 2
 sh "$SELF/snapshot.sh" --tree --root "$prerequisite" --out "$w/$side-prerequisite-after" || exit 2
 cmp -s "$w/$side-prerequisite-snapshot" "$w/$side-prerequisite-after" || fail 'prerequisite evidence changed during comparison'
done
sh "$SELF/artifact-readers.sh" --root "$root" --artifact-root "$left" --stevedore "$stevedore" --out "$w/readers-after" || exit 2
sh "$SELF/artifact-readers.sh" --root "$root" --artifact-root "$right" --stevedore "$stevedore" --out "$w/right-readers-after" || exit 2
cmp -s "$w/readers/profile.tsv" "$w/right-readers-after/profile.tsv" || fail 'right reader context changed during comparison'
cmp -s "$w/readers/profile.tsv" "$w/readers-after/profile.tsv" || fail 'reader context changed during comparison'
rule_id=artifact-equivalence
[ "$phase" != before-sign ] || rule_id=$rule_id-before-sign
printf 'schema\tshipyard-policy/v1\nidentity\tscope\t%s-observation\nidentity\texecution-authority\tnone\nidentity\tproducer-status\t%s\n' "$rule_id" "$producer_status" > "$w/report"
for file in plan.tsv left-inventory.tsv right-inventory.tsv left-conformance.tsv right-conformance.tsv inputs.tsv pairs.tsv readers.tsv native.tsv stdout.log stderr.log;do
 printf 'identity\t%s-sha256\t%s\n' "$file" "$(sha "$evidence/$file")" >> "$w/report"
done
verdict=pass;[ "$producer_status" = 0 ] || verdict=fail
printf 'result\t%s\t%s\tcomplete-comparable-roles\tnative-static-comparison\t\n' "$rule_id" "$verdict" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
if [ "$mode" = produce ];then cp "$w/report" "$evidence/observation.tsv";else
 cmp -s "$w/report" "$evidence/observation.tsv" || fail 'comparison report differs from fresh verification'
 pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending";ln "$pending" "$out" || exit 2;rm "$pending";pending=
fi
exit "$producer_status"
