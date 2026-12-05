#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-no-vendored-shipyard-test.sh -- inspect authored workflow action sources and tracked Shipyard package declarations.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
id=${1-}
[ "$id" = no-vendored-shipyard ] || exit 2
shift
root=;snapshot=;kind=auto
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-consumer-discovery.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
tab=$(printf '\t')
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
ownership() {
 policy_root=$(CDPATH='' cd "$SELF/../.." && pwd -P) || return 2
 if [ "$root" = "$policy_root" ];then owner=shipyard;return;fi
 origin_status=0
 sh "$SELF/git-read.sh" "$root" github-repository > "$w/origin" 2> "$w/origin-error" || origin_status=$?
 if [ "$origin_status" = 0 ];then
  owner=$(tr '[:upper:]' '[:lower:]' < "$w/origin")
  if [ "$owner" = mavergreen/shipyard ];then owner=shipyard;fi
 else owner=unknown;fi
}
inspect_config() {
 awk -F '\t' '$1=="subject" && $7=="tracked" && $2!~/(^|\/)tests?\// &&
  $2~/(^|\/)MavericksShipyardConfig[.]cmake$/ {print $2}' "$snapshot" > "$w/configs" || return 2
 while IFS= read -r encoded;do
  path=$(policy_decode_path "$encoded") || return 2
  case "$path:$owner" in
   MavericksShipyardConfig.cmake:shipyard)applicable=1;;
   MavericksShipyardConfig.cmake:unknown)
    result blocked "$path" 'the root package config cannot be bound to its owning Shipyard source' 'bind the exact Shipyard repository identity';;
   *)
    result fail "$path" 'a consumer carries the Shipyard package config in tracked source' 'remove the vendored copy and use the shared install action';;
  esac
 done < "$w/configs"
}
inspect_modules() {
 if [ ! -f "$w/staged/.gitmodules" ];then return 0;fi
 git_reader=$(command -v git) || return 2
 case "$git_reader" in /*);;*)return 2;;esac
 rc=0
 "$git_reader" config --file "$w/staged/.gitmodules" --no-includes --get-regexp '^submodule[.].*[.]url$' > "$w/urls" || rc=$?
 case "$rc" in 0|1);;*)return 2;;esac
 rc=0
 awk -v owner="$owner" -f "$SELF/github-repository.awk" -f - "$w/urls" <<'AWK' || rc=$?
  tolower(github_repository_origin($NF))=="mavergreen/shipyard" ||
   ((owner=="shipyard" || owner~/^mavergreen\//) && $NF~/^[.][.]\/shipyard([.]git)?$/) {found=1}
  END{exit !found}
AWK
 case "$rc" in
  0)result fail .gitmodules 'a submodule vendors the shared Shipyard source' 'remove the Shipyard submodule and use the shared install action';;
  1);;
  *)return 2;;
 esac
}
inspect_actions() {
 sh "$SELF/workflow/model.sh" read "$file" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$file" yaml || return 2
 awk -F '\t' '
  $1=="scalar" && $3=="string" &&
   $2~/^[$]\/(jobs\/[^\/]+\/steps|runs\/steps)\/[0-9]+\/uses$/ {
   target=tolower($4)
   if(target~/^mavergreen\/shipyard\/[.]github\/actions\/install(@|$)/) {
    actual=substr($4,index($4,"@")+1)
    if(actual~/^v1([.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*))?$/)print "approved\t" actual
    else print "unreleased\t" actual
   } else if(target~/^[.]\/(.*\/)?(mavergreen-)?shipyard\/[.]github\/actions\/install$/)print "vendored\t" $4
  }
 ' "$w/model" > "$w/uses" || return 2
 while IFS="$tab" read -r action ref;do
  case "$action" in
   approved)applicable=1;;
   unreleased)
    result fail "$path" "the shared install action names an unapproved release reference $ref" 'select @v1 or an exact published v1 release';;
   vendored)
    result fail "$path" "the workflow installs Shipyard from its own copy at $ref" 'use the shared remote install action';;
   *)return 2;;
  esac
 done < "$w/uses"
 rm "$w/model"
}
inspect() {
 ownership || return 2
 bound_owner=$owner
 inspect_config || return 2
 awk -F '\t' '
  $1=="subject" && $7=="tracked" {
   if($2==".gitmodules")print "modules\t" $2 "\t" $5
   if($2~/^[.]github\/(workflows\/[^\/]+[.]ya?ml|actions\/.+\/action[.]ya?ml)$/)
    print "workflow\t" $2 "\t" $5
  }
 ' "$snapshot" > "$w/subjects" || return 2
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 inspect_modules || return 2
 while IFS="$tab" read -r source_kind encoded digest;do
  [ "$source_kind" = workflow ] || continue
  path=$(policy_decode_path "$encoded") || return 2
  file=$w/staged/$path
  inspect_actions || return 2
 done < "$w/subjects"
}
applicable=0;bound_owner=
case "$kind" in
 auto|non-product)result not-applicable . 'no declared product checkout context' -;;
 product)
  if ! inspect;then
   result blocked . 'Shipyard consumer source coverage cannot be verified' 'restore complete supported workflows and tracked source'
  elif [ ! -s "$w/results" ];then
   if [ "$applicable" = 1 ];then result pass . 'observed Shipyard source or consumption uses the intended shared route' -
   else result not-applicable . 'no tracked Shipyard config, vendored declaration or install reference was observed' -;fi
  fi;;
 *)exit 2;;
esac
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current" ||
   { [ -n "$bound_owner" ] && { ! ownership || [ "$owner" != "$bound_owner" ]; }; };then
 : > "$w/results"
 result blocked . 'source or repository identity changed during Shipyard consumer inspection' 'check a fresh complete source snapshot and origin'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
