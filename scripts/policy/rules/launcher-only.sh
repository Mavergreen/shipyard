#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-launcher-only-test.sh -- use actual authored CMake-family invocations and scoped deviations.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1:-}" = launcher-only ] || exit 2
shift
root=;snapshot=;kind=auto
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-launcher-only.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
. "$SELF/../deviation-reason.sh"
tab=$(printf '\t')
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\tlauncher-only\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
deviations() {
 mkdir "$w/declarations" || return 2
 : > "$w/deviations" || return 2
 if [ -e "$root/INGREDIENTS.md" ] || [ -L "$root/INGREDIENTS.md" ];then
  sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/declarations/INGREDIENTS.md" || return 2
  sh "$SELF/../deviations.sh" "$w/declarations" > "$w/deviations" || return 2
 fi
 shipyard_deviation_facts < "$w/deviations" > "$w/facts"
}
shell_calls() {
 awk -v check=launcher-only -f "$SELF/../host-tools.awk" "$1" > "$w/calls"
}
workflow_calls() {
 sh "$SELF/workflow/model.sh" read "$1" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$1" yaml || return 2
 awk -f "$SELF/workflow/launcher-runs.awk" "$w/model" > "$w/steps" || return 2
 while IFS="$tab" read -r shell encoded;do
  printf '%s' "$encoded" | sh "$SELF/format.sh" decode > "$w/command" || return 2
  shell_calls "$w/command" || return 2
  if [ -s "$w/calls" ];then
   if [ "$shell" = unknown ];then return 2;fi
   cat "$w/calls" >> "$w/found" || return 2
  fi
 done < "$w/steps"
}
inspect() {
 : > "$w/found" || return 2
 case "$source_kind" in
  shell)shell_calls "$file" && cp "$w/calls" "$w/found";;
  workflow)workflow_calls "$file";;
 esac
}
case "$kind" in auto|non-product|product);;*)exit 2;;esac
if [ "$kind" != product ];then
 result not-applicable . 'no declared product checkout context' -
elif ! sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored";then
 result blocked . 'authored source ownership is unavailable' 'restore verified tracked source ownership'
else
 awk -F '\t' '
  $1=="subject" && $7=="tracked" {
   if($2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/)print "workflow\t" $2 "\t" $5
   else if($2~/[.]sh$/ && $2!~/^tests\//)print "shell\t" $2 "\t" $5
  }
 ' "$w/authored" > "$w/subjects"
 if [ ! -s "$w/subjects" ];then
  result not-applicable . 'no authored workflow or shipping shell source' -
 elif ! deviations;then
  result blocked INGREDIENTS.md 'launcher deviations cannot be verified' 'restore regular tracked declarations with a scope and reason'
 elif ! policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory";then
  result blocked . 'launcher source is unavailable or changed' 'restore unchanged regular tracked source'
 else
  while IFS="$tab" read -r source_kind encoded digest;do
   path=$(policy_decode_path "$encoded")
   file=$w/staged/$path
   rm -f "$w/model"
   if ! inspect > "$w/parser-out" 2> "$w/parser-error";then
    result blocked "$path" 'the workflow or command reader could not establish launcher use' 'restore supported authored source and the complete native reader'
   elif [ -s "$w/found" ];then
    reason=$(shipyard_deviation_reason "$w/facts" shipyard-cmake-only "$path")
    if [ -n "$reason" ];then
     result exempt-with-record "$path" "$reason" 'retain the declared review and exit obligation'
    else
     commands=$(awk -F '\t' '!seen[$2]++ {line=line (line==""?"":", ") $2} END{print line}' "$w/found")
     result fail "$path" "shipping source invokes plain $commands" 'use the matching shipyard-cmake, shipyard-ctest or shipyard-cpack launcher'
    fi
   fi
  done < "$w/subjects"
  [ -s "$w/results" ] || result pass . 'shipping shell and applicable workflow steps contain no plain CMake-family invocations' -
 fi
fi
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
 : > "$w/results"
 result blocked . 'source changed during launcher inspection' 'check a fresh complete source snapshot'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
