#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-script-location-test.sh -- bind frozen workflow helper invocations to their actual shared location.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
root=;out=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--out)out=$2;;--snapshot)snapshot=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-script-location.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
. "$SELF/freeze-source-set.sh"
tab=$(printf '\t')
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\tscript-location\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
trusted_locator() {
 locator=$(awk '
  {line=$0;sub(/^[ \t]+/,"",line);sub(/[ \t]+$/,"",line)}
  line=="" || line~/^#/ || line~/^set -e(u)?$/ {next}
  line==". \"$(dirname \"$0\")/msc.sh\"" {print "@sibling";exit}
  line~/^[.][ \t]+(([.]\/)?(build\/)?msc[.]sh|"([.]\/)?(build\/)?msc[.]sh")$/ {
   sub(/^[.][ \t]+/,"",line);gsub(/"/,"",line);sub(/^[.]\//,"",line);print line
  }
  {exit}
 ' "$1")
 case "$locator" in
  @sibling)
   case "$1" in "$w/staged/"*)locator="${1%/*}/msc.sh";;*)return 1;;esac;;
  '')return 1;;
  *)locator="$w/staged/$locator";;
 esac
 [ -f "$locator" ]
}
trace() (
 script=$1;source_label=$2;checkout=$3;provider=$4;depth=$5;visited=$6
 if [ "$depth" -ge 32 ];then
  result blocked "$source_label" 'the source-bound wrapper chain exceeds the supported depth' 'use the installed shared helper or the canonical locator directly'
  exit 0
 fi
 scope=$(printf '%s\t%s' "$script" "$provider")
 if grep -qxF "$scope" "$visited";then exit 0;fi
 printf '%s\n' "$scope" >> "$visited"
 if [ "$provider" = unbound ] && [ "$checkout" = 1 ] && trusted_locator "$script";then
  if cmp -s "$locator" "$SELF/../templates/msc.sh";then provider=locator
  else provider=drifted;fi
 fi
 calls=$w/calls-$depth
 awk -v check=script-location -f "$SELF/../host-tools.awk" "$script" > "$calls" || exit 2
 if awk -F '\t' '$2=="@cwd" {moved=1} END{exit !moved}' "$calls";then checkout=0;fi
 while IFS="$tab" read -r line operation path;do
  subject=$source_label:$line
  case "$operation" in
   @cwd);;
   @location-override)provider=overridden;;
   @absolute-helper)
    result fail "$subject" 'the workflow hardcodes the installed Shipyard scripts directory' 'invoke the helper through SHIPYARD_SCRIPTS supplied by the shared installer';;
   @installed-helper)
    case "$provider" in
     installed)result pass "$subject" 'the same job has the required shared install export' -;;
     locator)result pass "$subject" 'the shell sources the tracked canonical Shipyard locator before invoking the helper' -;;
     drifted)result fail "$subject" 'the invoked locator differs from the canonical shared Shipyard source' 'copy the selected shared msc.sh template byte for byte';;
     overridden)result fail "$subject" 'an authored workflow environment replaces the shared Shipyard scripts export' 'use the export from the required shared installer';;
     unsupported)result blocked "$subject" 'the shell cannot prove the shared script location' 'use a supported shell and the shared install export';;
     *)
      if [ "$depth" = 0 ];then
       result fail "$subject" 'the helper has no verified installed export or canonical locator at its call site' 'require the shared install action before invoking the helper or source the canonical locator'
      else
       result blocked "$subject" 'a helper in the tracked wrapper lacks a resolved location or branch binding' 'bind the wrapper to the installed export or a directly sourced canonical locator'
      fi;;

    esac;;
   @exec|@shell)
    if [ -f "$w/staged/$path" ];then
     if [ "$checkout" = 1 ];then
      trace "$w/staged/$path" "$source_label/$path" "$checkout" "$provider" "$((depth+1))" "$visited" || exit 2
     elif [ "$provider" != installed ];then
      result blocked "$subject" 'the local wrapper cannot be bound to the selected checkout directory' 'use a direct shared helper or keep script invocation in the verified checkout'
     fi
    fi;;
   *)exit 2;;
  esac
 done < "$calls"
)
workflow() {
 rm -f "$w/model" || return 2
 sh "$SELF/workflow/model.sh" read "$w/staged/$path" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$w/staged/$path" yaml &&
 SHIPYARD_LOCAL_INSTALL=$local_install awk -f "$SELF/structured/json-library.awk" -f "$SELF/workflow/expressions.awk" \
  -f "$SELF/workflow/script-location-model.awk" "$w/model" > "$w/steps" || return 2
 while IFS="$tab" read -r job step checkout provider command;do
  : > "$w/visited"
  printf '%s' "$command" | sh "$SELF/format.sh" decode > "$w/step" || return 2
  trace "$w/step" "$path:$job/$step" "$checkout" "$provider" 0 "$w/visited" || return 2
 done < "$w/steps"
}
inspect() {
 sh "$SELF/source-scope.sh" "$root" "$w/source" --out "$w/authored" || return 2
 awk -F '\t' '
  $1=="subject" && $7=="tracked" {
   if($2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/)print "workflow\t" $2 "\t" $5
   else if($2==".github/actions/install/action.yml")print "installer\t" $2 "\t" $5
   else if($2~/[.](sh|bash)$/)print "shell\t" $2 "\t" $5
  }
 ' "$w/authored" > "$w/subjects" || return 2
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 local_install=0
 policy_root=$(CDPATH='' cd "$SELF/../.." && pwd -P) || return 2
 if [ "$root" = "$policy_root" ] ||
    { sh "$SELF/git-read.sh" "$root" github-repository > "$w/origin" 2>/dev/null &&
      grep -ixq 'Mavergreen/shipyard' "$w/origin"; };then
  if cmp -s "$w/staged/.github/actions/install/action.yml" "$policy_root/.github/actions/install/action.yml" &&
     cmp -s "$w/staged/scripts/policy/shipyard-install-environment.sh" "$SELF/shipyard-install-environment.sh";then
   local_install=1
  fi
 fi
 while IFS="$tab" read -r source_kind encoded digest;do
  [ "$source_kind" = workflow ] || continue
  path=$(policy_decode_path "$encoded") || return 2
  workflow || return 2
 done < "$w/subjects"
}
sh "$SELF/snapshot.sh" --root "$root" --out "$w/source"
if [ -n "$snapshot" ];then cmp -s "$snapshot" "$w/source" || exit 2;fi
if ! inspect;then result blocked . 'the authored workflow script bindings could not be resolved' 'restore complete supported tracked source';fi
if ! sh "$SELF/snapshot.sh" --root "$root" --out "$w/current" || ! cmp -s "$w/source" "$w/current";then
 : > "$w/results"
 result blocked . 'source changed during script location inspection' 'check a fresh complete source snapshot'
fi
if [ ! -s "$w/results" ];then result not-applicable . 'no shared helper location was observed in the workflow shell source' -;fi
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
sort -u "$w/results" > "$w/ordered"
cat "$w/ordered" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/ordered")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
awk -F '\t' '$1=="result" && $3=="blocked" {blocked=1} $1=="result" && $3=="fail" {failed=1} END{exit blocked?2:failed?1:0}' "$w/report"
