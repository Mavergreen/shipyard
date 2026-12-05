#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-registry-member-test.sh -- only a source-observed package producer has a registry membership obligation.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
id=${1-}
case "$id" in registry-member|artifact-gate-wired|target-required);;*)exit 2;;esac
shift
root=;snapshot=;kind=auto
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-package-source.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
. "$SELF/../deviation-reason.sh"
tab=$(printf '\t')
: > "$w/results";: > "$w/edges"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"; }
declare_role() {
 printf '%s\t%s\t%s\n' "$1" "$encoded" "${2:-}" >> "$w/edges"
}
script_calls() {
 awk -v check=package-source -f "$SELF/../host-tools.awk" "$1" > "$w/calls" || return 2
 scope=$2
 if awk -F '\t' '$2=="@cwd" {moved=1} END{exit !moved}' "$w/calls";then scope=@unknown;fi
 while IFS="$tab" read -r line command operand;do
  case "$command" in
   @cwd);;
   @opaque)declare_role unresolved || return 2;;
   @exec|@shell)
    if [ "$scope" = . ];then declare_role edge "$operand" || return 2
    elif [ "$scope" != @unknown ];then declare_role edge "$scope/$operand" || return 2
    else declare_role unresolved || return 2;fi;;
   @package-path)
    case "$source_kind" in workflow|action)declare_role package || return 2;;esac;;
   pkgbuild|productbuild|build_component_pkg.sh|set_install_floor.sh|sign_and_appcast.sh|package-pkg.sh|stevedore\ *)
    declare_role producer || return 2;;
   *)return 2;;
  esac
 done < "$w/calls"
}
workflow_calls() {
 rm -f "$w/model" || return 2
 sh "$SELF/workflow/model.sh" read "$file" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$file" yaml &&
 awk -f "$SELF/workflow/package-source.awk" "$w/model" > "$w/steps" || return 2
 while IFS="$tab" read -r role target program;do
  case "$role" in
   dependency)declare_role edge "$target" || return 2;;
   action)
    action_found=0
    for suffix in action.yml action.yaml;do
     potential=$target/$suffix
     if [ -f "$w/staged/$potential" ];then declare_role edge "$potential" || return 2;action_found=1;fi
    done
    if [ "$action_found" = 0 ];then declare_role unresolved || return 2;fi;;
   package)declare_role package || return 2;;
   run)
    printf '%s' "$program" | sh "$SELF/format.sh" decode > "$w/command" || return 2
    script_calls "$w/command" "$target" || return 2;;
   *)return 2;;
  esac
 done < "$w/steps"
}
discover() {
 sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored" || return 2
 awk -F '\t' '
  $1=="subject" && $7=="tracked" && $2!~/(^|\/)tests?\// {
   if($2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/)kind="workflow"
   else if($2~/(^|\/)action[.]ya?ml$/)kind="action"
   else if($2~/[.]sh$/)kind="shell"
   else if($2~/[.]cmake$/ || $2~/(^|\/)CMakeLists[.]txt$/)kind="cmake"
   else next
   print kind "\t" $2 "\t" $5
  }
 ' "$w/authored" > "$w/subjects" || return 2
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 while IFS="$tab" read -r source_kind encoded digest;do
  path=$(policy_decode_path "$encoded") || return 2
  file=$w/staged/$path
  declare_role member "$source_kind" || return 2
  case "$source_kind" in
   shell) script_calls "$file" . || return 2;;
   action|workflow) workflow_calls || return 2;;
   cmake)
    awk -f "$SELF/cmake-packager.awk" "$file" > "$w/cmake" || return 2
    if [ -s "$w/cmake" ];then declare_role producer || return 2;fi;;
  esac
 done < "$w/subjects"
 awk -f "$SELF/package-source-closure.awk" "$w/edges" > "$w/scope" || return 2
}
check_artifact_wiring() {
 IFS="$tab" read -r producer shipped unresolved < "$w/scope"
 if [ "$producer" = 0 ];then result not-applicable . 'no package producer was observed in authored source' -;return;fi
 release=.github/workflows/release.yml
 if [ ! -f "$w/staged/$release" ];then release=.github/workflows/release.yaml;fi
 if [ ! -f "$w/staged/$release" ];then
  result not-applicable . 'no authored product release workflow collects package artifacts' -;return
 fi
 if ! read_deviations;then
  result blocked INGREDIENTS.md 'package scope deviations could not be verified' 'restore source-bound scoped declarations';return
 fi
 library=$(shipyard_deviation_reason "$w/facts" pkg-builder-library "$release")
 if [ -n "$library" ] && [ "$shipped:$unresolved" = 0:0 ];then
  result exempt-with-record "$release" "$library" 'retain the declared package-builder library scope';return
 fi
 reason=$(shipyard_deviation_reason "$w/facts" artifact-conformance "$release")
 if [ -n "$reason" ];then
  result exempt-with-record "$release" "$reason" 'retain the scoped artifact conformance obligation';return
 fi
 self_scripts=0
 if [ -f "$root/MavericksShipyardConfig.cmake" ] && [ ! -L "$root/MavericksShipyardConfig.cmake" ];then
  self_scripts=1
  for helper in artifact-facts.sh check-artifact-conformance.sh assert-tree-clean.sh assert_appcast_upgradeable.sh;do
   if ! cmp -s "$w/staged/scripts/$helper" "$SELF/../$helper";then self_scripts=0;fi
  done
 fi
 local_publisher=
 for suffix in yml yaml;do
  candidate=.github/workflows/publish-release.$suffix
  if [ -f "$w/staged/$candidate" ];then
   if sh "$SELF/workflow/publisher-retry.sh" --contract release-assets-complete \
     --workflow "$w/staged/$candidate" --out "$w/publisher-$suffix" > "$w/publisher-log" 2>&1;then
    local_publisher=./$candidate
   fi
  fi
 done
 if ! sh "$SELF/workflow/model.sh" read "$w/staged/$release" --out "$w/release-model" ||
    ! sh "$SELF/structured/bind-source.sh" "$w/release-model" "$w/staged/$release" yaml ||
    ! SHIPYARD_ARTIFACT_SELF=$self_scripts SHIPYARD_ARTIFACT_LOCAL_PUBLISHER=$local_publisher \
      awk -f "$SELF/structured/json-library.awk" -f "$SELF/workflow/expressions.awk" \
      -f "$SELF/workflow/artifact-wiring.awk" "$w/release-model" > "$w/wiring";then
  result blocked "$release" 'the source-bound package conformance path cannot be verified' 'restore supported release workflow and reader inputs';return
 fi
 IFS= read -r verdict < "$w/wiring"
 case "$verdict" in
  pass)result pass "$release" 'the publisher consumes the directory from a required final conformance gate' -;;
  fail)result fail "$release" 'the release artifact is not bound to an earlier required final conformance step' 'check the exact final directory before the required artifact upload and publisher';;
  unresolved-mutation)result blocked "$release" 'steps between conformance and artifact collection may change the checked payload' 'place the final conformance check immediately before collection';;
  unresolved)result blocked "$release" 'no supported artifact publisher was identified' 'bind the package collection to the shared publisher';;
  *)return 2;;
 esac
}
# spec: tests/policy-target-required-test.sh -- use the same authored package scope as the checkout packaging gate.
check_target_acceptance() {
 IFS="$tab" read -r producer shipped unresolved < "$w/scope"
 if [ "$producer" = 0 ];then result not-applicable . 'no package producer was observed in authored source' -;return;fi
 if ! read_deviations;then
  result blocked INGREDIENTS.md 'package scope deviations could not be verified' 'restore source-bound scoped declarations';return
 fi
 library=$(shipyard_deviation_reason "$w/facts" pkg-builder-library .github/workflows/release.yml)
 if [ -n "$library" ] && [ "$shipped" = 0 ];then
  if [ "$unresolved" = 1 ];then
   result blocked . 'the declared package-builder library has unresolved workflow entry points' 'bind the exact authored workflow shell and action paths'
  else
   result exempt-with-record . "$library" 'retain the declared package-builder library scope'
  fi
  return
 fi
 # spec: tests/policy-target-required-test.sh -- an uncalled packaging tool or probe does not establish a package release.
 if [ "$shipped" = 0 ];then
  if [ "$unresolved" = 1 ] && { [ -f "$w/staged/.github/workflows/release.yml" ] || [ -f "$w/staged/.github/workflows/release.yaml" ]; };then
   result blocked . 'the reachable package release scope could not be verified' 'bind the authored package producer to the release workflow'
  else
   result not-applicable . 'no authored workflow package production was observed' -
  fi
  return
 fi
 sh "$SELF/rules/target-gap.sh" target-required --root "$root" --snapshot "$snapshot" --kind "$kind" > "$w/target-report" || return 2
 sh "$SELF/format.sh" validate "$w/target-report" || return 2
 awk -F '\t' '$1=="result" {print}' "$w/target-report" >> "$w/results"
}
repository_identity() {
 origin_status=0
 sh "$SELF/git-read.sh" "$root" github-repository > "$w/origin" 2> "$w/origin-error" || origin_status=$?
 ci_name=${GITHUB_REPOSITORY:-}
 if [ -n "$ci_name" ];then
  printf '%s\n' "$ci_name" | awk -v github_repository_query=name -f "$SELF/github-repository.awk" > "$w/repository" || return 2
  if [ "$origin_status" = 0 ];then
   a=$(tr '[:upper:]' '[:lower:]' < "$w/origin");b=$(tr '[:upper:]' '[:lower:]' < "$w/repository")
   [ "$a" = "$b" ] || return 2
  fi
 elif [ "$origin_status" = 0 ];then
  cp "$w/origin" "$w/repository" || return 2
 else return "$origin_status";fi
}
read_deviations() {
 mkdir "$w/declarations" || return 2
 : > "$w/deviations"
 if [ -e "$root/INGREDIENTS.md" ] || [ -L "$root/INGREDIENTS.md" ];then
  sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/declarations/INGREDIENTS.md" &&
  sh "$SELF/../deviations.sh" "$w/declarations" > "$w/deviations" || return 2
 fi
 shipyard_deviation_facts < "$w/deviations" > "$w/facts"
}
read_registry() {
 for catalogue in product-names retiring-cross-names;do
  [ -f "$SELF/../$catalogue" ] && [ ! -L "$SELF/../$catalogue" ] &&
  cp "$SELF/../$catalogue" "$w/$catalogue" || return 2
 done
 MAVERGREEN_PRODUCT_NAMES="$w/product-names" MAVERGREEN_RETIRING_CROSS_NAMES="$w/retiring-cross-names" \
  sh "$SELF/../product-name.sh" graph-products > "$w/products" || return 2
 for catalogue in product-names retiring-cross-names;do
  [ ! -L "$SELF/../$catalogue" ] && cmp -s "$SELF/../$catalogue" "$w/$catalogue" || return 2
 done
}
check_membership() {
 IFS="$tab" read -r producer shipped unresolved < "$w/scope"
 if [ "$producer" = 0 ];then result not-applicable . 'no package producer was observed in authored source' -;return;fi
 repository_status=0;repository_identity || repository_status=$?
 case "$repository_status" in
  0);;
  1)result not-applicable . 'no GitHub repository identity was declared' -;return;;
  *)result blocked . 'the checkout repository identity cannot be bound' 'use matching literal GitHub checkout metadata';return;;
 esac
 cp "$w/repository" "$w/bound-repository"
 IFS= read -r repository < "$w/repository"
 repo=$(printf '%s' "${repository#*/}" | tr '[:upper:]' '[:lower:]')
 if ! read_deviations;then
  result blocked INGREDIENTS.md 'package scope deviations could not be verified' 'restore source-bound scoped declarations';return
 fi
 release=.github/workflows/release.yml
 library=$(shipyard_deviation_reason "$w/facts" pkg-builder-library "$release")
 layout=$(shipyard_deviation_reason "$w/facts" product-layout "$release")
 if [ -n "$library" ];then
  if [ "$shipped" = 0 ] && [ "$unresolved" = 1 ];then
   result blocked "$repository" 'the declared package-builder library has unresolved workflow entry points' 'bind the exact authored workflow shell and action paths';return
  fi
  if [ "$shipped" = 0 ];then
   result exempt-with-record "$repository" "$library" 'retain the declared package-builder library scope';return
  fi
  result fail "$repository" 'a release workflow performs package work despite the package-builder library declaration' 'remove the library declaration or move packaged release work to its producer';return
 fi
 if [ -n "$layout" ];then result exempt-with-record "$repository" "$layout" 'retain the declared product layout scope';return;fi
 if ! read_registry;then
  result blocked "$repository" 'the selected shared product registry cannot be verified' 'restore the complete shared product registry and native validator';return
 fi
 if awk -F '\t' -v repo="$repo" '$2==repo {found=1} END{exit !found}' "$w/products";then
  result pass "$repository" 'the shared registry assigns at least one product to this package producer' -
 else
  result fail "$repository" 'the shared registry assigns no product to this package producer' 'register the repository and product short name in the shared registry'
 fi
}
case "$kind" in
 auto|non-product)result not-applicable . 'no declared product checkout context' -;;
 product)
  if discover;then
   case "$id" in registry-member)check_membership;;artifact-gate-wired)check_artifact_wiring;;target-required)check_target_acceptance || exit 2;;esac
  else result blocked . 'authored package producer scope cannot be verified' 'restore complete supported workflow and script source';fi;;
 *)exit 2;;
esac
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current" ||
   { [ -f "$w/bound-repository" ] && { ! repository_identity || ! cmp -s "$w/bound-repository" "$w/repository"; }; };then
 : > "$w/results"
 result blocked . 'source or repository identity changed during package producer inspection' 'check a fresh complete source snapshot and origin'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
