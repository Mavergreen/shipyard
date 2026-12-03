#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-compatibility-artifact-test.sh -- compatibility observations require fresh full conformance, complete native member discovery, actual strict results and source/artifact/reader/analyzer/reference bindings.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
scripts=$(CDPATH='' cd "$SELF/.." && pwd -P)
mode=${1-};[ $# -gt 0 ] && shift
case "$mode" in produce|verify);;*)exit 2;;esac
. "$scripts/lib/compatibility-ambient.sh"
shipyard_compatibility_ambient || exit 2
[ -z "${MAVERGREEN_OBJC_REPORT_DIR-}" ] || exit 2
root=;plan=;dist=;prerequisite=;evidence=;out=;phase=final
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--plan)plan=$2;;--dist)dist=$2;;--artifact-evidence)prerequisite=$2;;--evidence)evidence=$2;;--out)out=$2;;--phase)phase=$2;;*)exit 2;;esac
 shift 2
done
case "$phase" in before-sign|final);;*)exit 2;;esac
[ -d "$root" ] && [ -f "$plan" ] && [ ! -L "$plan" ] && [ -d "$dist" ] && [ -d "$prerequisite" ] && [ ! -L "$prerequisite" ] && [ -n "$evidence" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P);dist=$(CDPATH='' cd "$dist" && pwd -P);prerequisite=$(CDPATH='' cd "$prerequisite" && pwd -P)
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path "$dist" "$prerequisite" || exit 2
absolute_new() {
 case "$1" in /*)new_path=$1;;*)new_path=$PWD/$1;;esac
 new_parent=$(CDPATH='' cd "$(dirname "$new_path")" && pwd -P) || return 2
 new_path=$new_parent/$(basename "$new_path")
 for boundary in "$root" "$dist" "$prerequisite";do case "$new_path/" in "$boundary/"*)return 2;;esac;done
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
evidence_prepare_path "$dist" "$prerequisite" "$evidence" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-observation.XXXXXX");pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
mkdir "$w/home" "$w/tmp"
fail() { printf 'compatibility-observation: %s\n' "$1" >&2;exit 2; }
sha() { shasum -a 256 < "$1" > "$w/hash" || exit 2;read -r digest rest < "$w/hash" || exit 2;printf '%s\n' "$digest"; }
cp "$plan" "$w/plan.tsv"
sh "$SELF/release-plan-format.sh" "$w/plan.tsv" || exit 2
sh "$SELF/regular-output-tree.sh" "$prerequisite" || exit 2
sh "$SELF/snapshot.sh" --tree --root "$prerequisite" --out "$w/prerequisite.tsv" || exit 2
sh "$SELF/artifact-observation.sh" verify --phase "$phase" --root "$root" --plan "$w/plan.tsv" --dist "$dist" --evidence "$prerequisite" --out "$w/conformance.tsv" || fail 'fresh passing artifact conformance is required'
cp "$prerequisite/inventory.tsv" "$w/inventory.tsv"
mkdir "$w/dist";cp -pR "$dist/." "$w/dist/" || exit 2
sh "$SELF/artifact-inventory.sh" --phase "$phase" --root "$root" --plan "$w/plan.tsv" --dist "$w/dist" --expected "$w/inventory.tsv" --out "$w/frozen-inventory" || fail 'distribution changed while freezing inputs'
host_home=${HOME:-$w/home}
host_home=$(CDPATH='' cd "$host_home" && pwd -P) || exit 2
for boundary in "$root" "$dist" "$prerequisite" "$evidence";do case "$host_home/" in "$boundary/"*)host_home=$w/home;;esac;done
setup() {
 env -i PATH="$trusted_path" LC_ALL=C LANG=C TZ=UTC HOME="$host_home" TMPDIR="$w/tmp/" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 sh "$@" < /dev/null
}
stevedore=$(setup "$scripts/fetch_stevedore.sh") || fail 'pinned package reader is unavailable'
sh "$SELF/artifact-readers.sh" --root "$root" --artifact-root "$dist" --stevedore "$stevedore" --out "$w/readers" || exit 2
cmp -s "$w/readers/profile.tsv" "$prerequisite/readers.tsv" || fail 'conformance reader context differs'
. "$SELF/artifact-reader-environment.sh"
artifact_reader_environment "$w/readers" || exit 2
native() {
 env -i PATH="$trusted_path" LC_ALL=C LANG=C TZ=UTC HOME="$host_home" TMPDIR="$w/tmp/" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 MAVERICKS_DEVIATIONS_ROOT="$root" STEVEDORE="$stevedore" NM="$NM" LIPO="$LIPO" OTOOL="$OTOOL" AR="$AR" STRINGS="$STRINGS" sh "$@" < /dev/null
}
analyzer_context() {
 context_dir=$1;mkdir "$context_dir"
 prefix=$(setup "$scripts/fetch_drydock.sh" "$scripts/../components/drydock") || return 4
 references=$(env -i PATH="$trusted_path" LC_ALL=C HOME="$host_home" MAVERGREEN_DRYDOCK_PREFIX="$prefix" sh "$scripts/objc-reference-dir.sh") || return 4
 for directory in "$prefix" "$references";do
  for boundary in "$root" "$dist" "$prerequisite" "$evidence";do case "$directory/" in "$boundary/"*)return 2;;esac;done
  sh "$SELF/regular-output-tree.sh" "$directory" || return 2
 done
 sh "$SELF/artifact-readers.sh" --root "$root" --artifact-root "$dist" --stevedore "$stevedore" --drydock "$prefix/bin/drydock-objc" --out "$context_dir/readers" || return 2
 sh "$SELF/snapshot.sh" --tree --root "$prefix" --out "$context_dir/analyzer.tsv" || return 2
 sh "$SELF/snapshot.sh" --tree --root "$references" --out "$context_dir/references.tsv" || return 2
 cp "$scripts/../components/drydock/version" "$context_dir/pin" || return 2
 printf '%s' "$references" | sh "$SELF/format.sh" encode > "$context_dir/reference-path" || return 2
}
native "$SELF/compatibility-members.sh" "$w/inventory.tsv" "$prerequisite/facts.txt" "$w/dist" "$root" "$w/members" || exit "$?"
cp "$w/members/programs.tsv" "$w/programs.tsv";cp "$w/members/trees.tsv" "$w/trees.tsv"
observation_kind=raw-program
if awk -F '\t' '$3~/^(package|standalone)$/ {found=1} END{exit !found}' "$w/programs.tsv";then observation_kind=packed-program;fi
analyzer_context "$w/context" || exit "$?"
cp "$w/context/readers/profile.tsv" "$w/analyzer-readers.tsv"
for file in analyzer.tsv references.tsv pin reference-path;do cp "$w/context/$file" "$w/$file";done
. "$scripts/deviation-reason.sh"
source_facts() {
 declarations=$(sh "$scripts/deviations.sh" "$root") || return 2
 printf '%s\n' "$declarations" | shipyard_deviation_facts > "$1"
}
source_facts "$w/declarations.tsv" || exit 2
: > "$w/required-source"
tab=$(printf '\t')
while IFS="$tab" read -r id role kind asset encoded_member target root_kind member_digest;do
 member=$(printf '%s' "$encoded_member" | sh "$SELF/format.sh" decode) || exit 2
 shipyard_deviation_reasons "$w/declarations.tsv" objc-api "$member" > "$w/exception-locators"
 while IFS= read -r reason;do
  locator=${reason%% *};exception_path=${locator#evidence=};exception_path=${exception_path%#*}
  printf '%s\n' "$exception_path" >> "$w/required-source"
 done < "$w/exception-locators"
done < "$w/programs.tsv"
source_context() {
 set -- --root "$root" --out "$1"
 while IFS= read -r required;do set -- "$@" --require "$required";done < "$w/required-source"
 sh "$SELF/snapshot.sh" "$@"
}
source_context "$w/source.tsv" || exit 2
[ "$(sha "$w/source.tsv")" = "$(awk -F '\t' '$1=="identity" && $2=="source-snapshot-sha256" {print $3}' "$w/plan.tsv")" ] || fail 'source context differs from release plan'
tab=$(printf '\t')
printf 'schema\tshipyard-compatibility-inputs/v1\n' > "$w/subjects.tsv"
subjects=0
while IFS="$tab" read -r id role kind asset encoded_member target root_kind member_digest;do
 member=$(printf '%s' "$encoded_member" | sh "$SELF/format.sh" decode) || exit 2
 case "$kind" in program)member_root=$w/dist;;*)member_root=$w/members/roots/$role;;esac
 case "$target" in universal)archs='arm64 x86_64';;*)archs=$target;;esac
 printf 'artifact\t%s\t' "$id" >> "$w/subjects.tsv"
 printf '%s' "$member_root/$member" | sh "$SELF/format.sh" encode >> "$w/subjects.tsv";printf '\t%s\t' "$archs" >> "$w/subjects.tsv"
 printf '%s' "$member_root" | sh "$SELF/format.sh" encode >> "$w/subjects.tsv";printf '\ncontext\t%s\treferences\t' "$id" >> "$w/subjects.tsv"
 printf '%s' "$references" | sh "$SELF/format.sh" encode >> "$w/subjects.tsv";printf '\n' >> "$w/subjects.tsv"
 subjects=$((subjects+2))
 if [ "$root_kind" = volume ];then printf 'context\t%s\troot-kind\tvolume\n' "$id" >> "$w/subjects.tsv";subjects=$((subjects+1));fi
done < "$w/programs.tsv"
printf 'end\t%s\n' "$subjects" >> "$w/subjects.tsv"
files='programs.tsv trees.tsv source.tsv plan.tsv inventory.tsv prerequisite.tsv conformance.tsv declarations.tsv analyzer-readers.tsv analyzer.tsv references.tsv pin reference-path'
if [ "$mode" = produce ];then
 mkdir -m 700 "$evidence"
 for file in $files subjects.tsv;do cp "$w/$file" "$evidence/$file";done
 cp "$w/readers/profile.tsv" "$evidence/readers.tsv"
 producer_status=0
 native "$scripts/assert_binary_compatible.sh" --subjects "$w/subjects.tsv" --observations "$evidence/native.tsv" > "$evidence/stdout.log" 2> "$evidence/stderr.log" || producer_status=$?
else
 sh "$SELF/regular-output-tree.sh" "$evidence" || exit 2
 for file in $files subjects.tsv readers.tsv native.tsv stdout.log stderr.log observation.tsv;do [ -f "$evidence/$file" ] && [ ! -L "$evidence/$file" ] || exit 2;done
 for file in $files;do cmp -s "$w/$file" "$evidence/$file" || fail 'saved compatibility input context changed';done
 cmp -s "$w/readers/profile.tsv" "$evidence/readers.tsv" || exit 2
 sh "$SELF/format.sh" validate "$evidence/observation.tsv" || exit 2
 producer_status=$(awk -F '\t' '$1=="identity" && $2=="producer-status" {print $3}' "$evidence/observation.tsv")
fi
case "$producer_status" in 0|1);;4)cat "$evidence/stderr.log" >&2;exit 4;;*)fail 'native compatibility did not complete';;esac
result_status=0
sh "$SELF/compatibility-result.sh" "$evidence/subjects.tsv" "$evidence/declarations.tsv" "$evidence/native.tsv" "$producer_status" || result_status=$?
[ "$result_status" = "$producer_status" ] || fail 'native observations disagree with completed compatibility checks'
if [ "$mode" = verify ];then
 replay_status=0
 native "$scripts/assert_binary_compatible.sh" --subjects "$w/subjects.tsv" --observations "$w/replay.tsv" > "$w/replay.out" 2> "$w/replay.err" || replay_status=$?
 [ "$replay_status" != 4 ] || { cat "$w/replay.err" >&2;exit 4; }
 [ "$replay_status" = "$producer_status" ] || fail 'fresh strict analysis changed outcome'
 sh "$SELF/compatibility-result.sh" "$w/subjects.tsv" "$w/declarations.tsv" "$w/replay.tsv" "$replay_status" || [ "$?" = 1 ] || exit 2
 for source in "$evidence/native.tsv" "$w/replay.tsv";do
  awk -F '\t' '$1!="identity" || $2!="input-frame-sha256"' "$source" > "$w/normalized"
  case "$source" in "$evidence/native.tsv")cp "$w/normalized" "$w/original-normalized";;*)cmp -s "$w/original-normalized" "$w/normalized" || fail 'fresh strict observations differ';;esac
 done
fi
: > "$w/trees-after.tsv"
while IFS="$tab" read -r role tree_digest;do
 sh "$SELF/snapshot.sh" --tree --root "$w/members/roots/$role" --out "$w/$role-after.tree" || exit 2
 printf '%s\t%s\n' "$role" "$(sha "$w/$role-after.tree")" >> "$w/trees-after.tsv"
done < "$w/trees.tsv"
cmp -s "$w/trees.tsv" "$w/trees-after.tsv" || fail 'extracted members changed during analysis'
for selection in original frozen;do
 case "$selection" in original)current_dist=$dist;;*)current_dist=$w/dist;;esac
 sh "$SELF/artifact-inventory.sh" --phase "$phase" --root "$root" --plan "$w/plan.tsv" --dist "$current_dist" --expected "$w/inventory.tsv" --out "$w/$selection-after" || exit 2
done
sh "$SELF/regular-output-tree.sh" "$prerequisite" || exit 2
sh "$SELF/snapshot.sh" --tree --root "$prerequisite" --out "$w/prerequisite-after" || exit 2
cmp -s "$w/prerequisite.tsv" "$w/prerequisite-after" || fail 'conformance evidence changed during analysis'
analyzer_context "$w/context-after" || exit "$?"
for file in analyzer.tsv references.tsv pin reference-path;do cmp -s "$w/$file" "$w/context-after/$file" || fail 'analyzer/reference context changed during analysis';done
cmp -s "$w/analyzer-readers.tsv" "$w/context-after/readers/profile.tsv" || fail 'reader/analyzer invocation context changed during analysis'
source_context "$w/source-after" || exit 2
cmp -s "$w/source.tsv" "$w/source-after" || fail 'source context changed during analysis'
source_facts "$w/declarations-after" || exit 2
cmp -s "$w/declarations.tsv" "$w/declarations-after" || fail 'source declarations changed during analysis'
rule_id=$observation_kind-compatibility
[ "$phase" != before-sign ] || rule_id=$rule_id-before-sign
printf 'schema\tshipyard-policy/v1\nidentity\tscope\t%s-observation\nidentity\texecution-authority\tnone\nidentity\tproducer-status\t%s\n' "$rule_id" "$producer_status" > "$w/report"
for file in $files subjects.tsv readers.tsv native.tsv stdout.log stderr.log;do
 printf 'identity\t%s-sha256\t%s\n' "$file" "$(sha "$evidence/$file")" >> "$w/report"
done
verdict=pass;[ "$producer_status" = 0 ] || verdict=fail
printf 'result\t%s\t%s\tcomplete-source-programs\tnative-strict-analysis\t\n' "$rule_id" "$verdict" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
if [ "$mode" = produce ];then cp "$w/report" "$evidence/observation.tsv";else
 cmp -s "$w/report" "$evidence/observation.tsv" || fail 'compatibility report differs from fresh verification'
 pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending";ln "$pending" "$out" || exit 2;rm "$pending";pending=
fi
exit "$producer_status"
