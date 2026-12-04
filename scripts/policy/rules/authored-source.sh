#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-shell-helper-names-test.sh and tests/policy-cmake-user-registry-test.sh -- use checkout ownership for retired shell interfaces and discovery paths.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
id=${1-}
case "$id" in shell-helper-names|no-cmake-user-registry);;*)exit 2;;esac
shift
root=;snapshot=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-authored-source.XXXXXX");trap 'rm -rf "$w"' EXIT
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"; }
registry_deviations() {
 mkdir "$w/declarations" || return 2
 : > "$w/deviations" || return 2
 if [ -e "$root/INGREDIENTS.md" ] || [ -L "$root/INGREDIENTS.md" ];then
  sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/declarations/INGREDIENTS.md" || return 2
  sh "$SELF/../deviations.sh" "$w/declarations" > "$w/deviations" || return 2
 fi
 . "$SELF/../deviation-reason.sh"
 shipyard_deviation_facts < "$w/deviations" > "$w/facts"
}
inspect_registry() {
 # spec: tests/check-family-conventions-3-test.sh -- whole-comment lines and tests explaining the old path do not ship it.
 status=0
 awk '!/^[[:space:]]*#/ && /[.]cmake\/package[s]/ {found=1} END{exit !found}' "$file" || status=$?
 case "$status" in
  0)
   reason=$(shipyard_deviation_reason "$w/facts" registry-read "$path")
   if [ -n "$reason" ];then
    result exempt-with-record "$path" "$reason" 'retain the declared review and exit obligation'
   else
    result fail "$path" 'shipping source still names the retired CMake user package registry' 'source the shared msc launcher or use the installed SHIPYARD_SCRIPTS location'
   fi ;;
  1) ;;
  *) result blocked "$path" 'CMake registry inspection did not complete' 'restore readable source';;
 esac
}
if ! sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored";then
 result blocked . 'authored source ownership is unavailable' 'restore verified tracked source ownership'
elif [ "$id" = no-cmake-user-registry ] && ! registry_deviations;then
 result blocked INGREDIENTS.md 'registry-read deviations are not verifiable' 'restore source-bound declarations with valid scope and reasons'
else
 awk -F '\t' -v rule="$id" '
  $1=="subject" && $7=="tracked" {
   if(rule=="shell-helper-names")selected=($2~/[.](sh|bash|bats)$/ || $4=="755")
   else selected=($2!~/^tests\// && ($2~/[.](sh|bash|bats|cmake|yml|yaml)$/ || $2~/(^|\/)CMakeLists[.]txt$/))
   if(selected)print $2 "\t" $3
  }
 ' "$w/authored" > "$w/subjects"
 tab=$(printf '\t');inspected=0
 while IFS="$tab" read -r encoded type;do
  case "$encoded" in *%*)path=$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode);;*)path=$encoded;;esac
  file=$root/$path
  if [ "$type" != file ] || [ ! -f "$file" ] || [ ! -r "$file" ] || [ -L "$file" ];then
   result blocked "$path" 'authored candidate is not a regular tracked file' 'restore source-bound regular inputs'
   continue
  fi
  if [ "$id" = no-cmake-user-registry ];then
   inspected=$((inspected+1))
   inspect_registry
   continue
  fi
  case "$path" in
   *.sh|*.bash|*.bats) ;;
   *)
    head -c 128 "$file" > "$w/header" || exit 2
    if ! awk 'NR==1 && /^#!.*[\/[:space:]](sh|bash|dash|ksh|zsh)([[:space:]]|$)/ {found=1} END{exit !found}' "$w/header";then
     continue
    fi ;;
  esac
  inspected=$((inspected+1))
  if ! awk -v check=shared-helpers -f "$SELF/../host-tools.awk" "$file" > "$w/aliases";then
   result blocked "$path" 'shell command inspection did not complete' 'restore the native command lexer and regular shell source'
  elif [ -s "$w/aliases" ];then
   while IFS="$tab" read -r line alias command_text;do
    result fail "$path:$line" "removed shared alias $alias" "use shipyard_${alias#mav_} through the installed shared helper"
   done < "$w/aliases"
  fi
 done < "$w/subjects"
 if [ ! -s "$w/results" ];then
  if [ "$inspected" = 0 ];then
   result not-applicable . 'no applicable tracked authored source' '-'
  elif [ "$id" = shell-helper-names ];then
   result pass . "no removed shared aliases in $inspected tracked authored shell scripts" '-'
  else
   result pass . "no retired CMake discovery paths in $inspected tracked shipping inputs" '-'
  fi
 fi
 mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
 set -- --root "$root" --out "$w/current"
 case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
 if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
  : > "$w/results"
  result blocked . 'source changed during authored file inspection' 'check a fresh complete source snapshot'
 fi
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
