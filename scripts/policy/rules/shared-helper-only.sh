#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-shared-helper-only-test.sh -- locate redefinitions and copies of the known shared helper entry points in the authored checkout.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = shared-helper-only ] || exit 2
shift
root=;snapshot=;kind=auto
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -r "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-shared-helper-only.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
tab=$(printf '\t');: > "$w/results"
catalog=$SELF/shared-helper-owners.tsv
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\tshared-helper-only\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
owner_state() {
 state=unknown;repository=
 policy_root=$(CDPATH='' cd "$SELF/../.." && pwd -P)
 if [ "$root" = "$policy_root" ];then state=provider
 elif sh "$SELF/git-read.sh" "$root" github-repository > "$w/repository" 2>/dev/null;then
  repository=$(tr '[:upper:]' '[:lower:]' < "$w/repository")
  if [ "$repository" = mavergreen/shipyard ];then state=provider
  else state=consumer;fi
 fi
}
# spec: Mavergreen/mavericks-vm d43f5d5a scripts/vendor/README.md and Shipyard 56b3fbf1 scripts/mavericks_fetch.sh -- bind the pre-install bootstrap to its one documented unchanged copy.
bootstrap_copy() {
 case "$repository:$path:$digest" in
  mavergreen/mavericks-vm:scripts/vendor/mavericks_fetch.sh:15f4fa14a804f98b102e0d6837578fcceb72dc322af95b95382811f7356bc855);;
  *)return 1;;
 esac
 if sh "$SELF/freeze-input.sh" "$root" "$snapshot" scripts/vendor/README.md "$w/bootstrap-readme" &&
    sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/bootstrap-ingredients" &&
    grep -Fq 'Mavergreen/shipyard/blob/v1.0.997/scripts/mavericks_fetch.sh' "$w/bootstrap-readme" &&
    grep -Fq 'scripts/vendor/mavericks_fetch.sh' "$w/bootstrap-ingredients";then
  result exempt-with-record "$path" 'the documented VM bootstrap uses the exact Shipyard fetch helper before Shipyard installation' 'revisit when the VM bootstrap can load the installed shared helper or its reviewed source pin changes'
 else
  result blocked "$path" 'the exact VM bootstrap copy lacks its checked-in source and purpose' 'restore the tracked bootstrap provenance and ingredients record'
 fi
}
report_owner() {
 if [ "$path" = "$provider" ];then
  case "$state" in
   provider)return;;
   unknown)result blocked "$location" "the shared owner of $symbol cannot be established" 'bind the checkout to its reviewed repository identity';return;;
  esac
 fi
 result fail "$location" "the protected shared helper $symbol belongs in Shipyard $provider" 'consume the Shipyard helper from the shared install or local sibling checkout'
}
definitions() {
 awk -F '\t' -v scope="$1" '
  FNR==NR {if($1==scope)owners[$2]=$3;next}
  $1~/^[0-9]+$/ && ($2 in owners) {print $1 "\t" $2 "\t" owners[$2]}
 ' "$catalog" "$2" > "$w/owned-definitions" || return 2
 while IFS="$tab" read -r line symbol provider;do
  location=$path:$line
  if [ "$source_kind" = workflow ];then location=$path;fi
  report_owner
 done < "$w/owned-definitions"
}
shell_definitions() {
 awk -v check=test-version-argv -f "$SELF/../host-tools.awk" "$1" > "$w/argv" &&
 awk -F '\t' '$1=="definition" && NF==3 {print $2 "\t" $3}' "$w/argv" > "$w/definitions" &&
 definitions shell "$w/definitions"
}
workflow_definitions() {
 rm -f "$w/model"
 sh "$SELF/workflow/model.sh" read "$file" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$file" yaml &&
 awk -v all_runners=1 -v include_composite=1 -f "$SELF/workflow/launcher-runs.awk" "$w/model" > "$w/steps" || return 2
 while IFS="$tab" read -r shell encoded;do
  printf '%s' "$encoded" | sh "$SELF/format.sh" decode > "$w/shell" && shell_definitions "$w/shell" || return 2
 done < "$w/steps"
}
inspect() {
 owner_state
 sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored" || return 2
 awk -F '\t' '$1=="subject" && $7=="tracked" && $2!~/(^|\/)tests?\// {
  if($2~/^[.]github\/(workflows\/[^\/]+[.]ya?ml|actions\/.+\/action[.]ya?ml)$/)role="workflow"
  else if($2~/[.]cmake$/ || $2~/(^|\/)CMakeLists[.]txt$/)role="cmake"
  else if($2~/[.](sh|bash)$/)role="shell"
  else next
  print role "\t" $2 "\t" $5
 }' "$w/authored" > "$w/subjects" &&
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 if [ ! -s "$w/subjects" ];then
  result not-applicable . 'no authored build helper sources were observed' -
  return
 fi
 while IFS="$tab" read -r source_kind encoded digest;do
  path=$(policy_decode_path "$encoded") || return 2
  file=$w/staged/$path
  symbol=${path##*/};location=$path
  provider=$(awk -F '\t' -v name="$symbol" '$1=="script" && $2==name {print $3}' "$catalog") || return 2
  if [ -n "$provider" ] && [ "$path:$state" != "$provider:provider" ];then
   if ! bootstrap_copy;then report_owner;fi
   continue
  fi
  case "$source_kind" in
   shell)shell_definitions "$file" || return 2;;
   cmake)
    awk -v shared_definitions=1 -f "$SELF/cmake-packager.awk" "$file" > "$w/definitions" &&
    definitions cmake "$w/definitions" || return 2;;
   workflow)workflow_definitions || return 2;;
   *)return 2;;
  esac
 done < "$w/subjects"
}
case "$kind" in
 auto|non-product)result not-applicable . 'no declared product checkout context' -;;
 product)
  if ! inspect;then result blocked . 'authored shared helper definitions cannot be verified' 'restore regular supported tracked script and workflow source'
  elif [ ! -s "$w/results" ];then result pass . 'authored code retains the protected shared helper owners' -;fi;;
 *)exit 2;;
esac
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
