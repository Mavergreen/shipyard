#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-derived-upstream-test.sh -- freeze the tracked hook and prove that its root pin precedes product configure.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = derived-upstream ] || exit 2
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-derived-upstream.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
. "$SELF/root-preserving-locator.sh"
tab=$(printf '\t')
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\tderived-upstream\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
tracked() {
 awk -F '\t' -v path="$1" '$1=="subject" && $2==path && $7=="tracked" {found=1} END{exit !found}' "$snapshot"
}
project_argv() {
 awk -v check=workflow-argv -f "$SELF/../host-tools.awk" "$1" > "$w/argv" &&
 awk -v mode="$2" -v hook="$hook" -f "$SELF/workflow/derived-upstream-argv.awk" "$w/argv" > "$w/sites"
}
inspect_hook() {
 sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$hook" "$w/hook" || return 2
 sh -n "$w/hook" >/dev/null 2>&1 && project_argv "$w/hook" hook || return 2
 if [ ! -s "$w/sites" ];then
  result fail "$hook" 'the tracked derivation does not write UPSTREAM_VERSION' 'write the derived pin at the checkout root'
  return 1
 fi
 if ! awk -F '\t' '$1=="writer" && NF==3 {found++;next} {unknown=1} END{exit unknown || found!=1}' "$w/sites" ||
    ! IFS="$tab" read -r role writer root_var < "$w/sites" ||
    ! awk -v writer="$writer" -v root_var="$root_var" -f "$SELF/derived-root-writer.awk" "$w/hook" > "$w/writer-evidence";then
  result blocked "$hook" 'the UPSTREAM_VERSION write could not be bound to the hook checkout root' 'derive the output path from the tracked hook location before writing'
  return 1
 fi
 if [ -s "$w/writer-evidence" ];then
  if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "${hook%/*}/msc.sh" "$w/locator" ||
     ! shipyard_root_preserving_locator "$w/locator";then
   result blocked "$hook" 'the sourced locator does not establish a preserved checkout root' 'use a verified shared locator before deriving the root pin'
   return 1
  fi
 fi
}
wrapper_configures() (
 relative=$1;depth=$2;visited=$3
 file=$w/staged/$relative
 [ -f "$file" ] || exit 1
 [ "$depth" -lt 32 ] && ! grep -qxF "$relative" "$visited" || exit 2
 probe="$w/wrapper-$depth"
 cp "$visited" "$probe.chain" || exit 2
 printf '%s\n' "$relative" >> "$probe.chain" || exit 2
 awk -v check=workflow-argv -f "$SELF/../host-tools.awk" "$file" > "$probe.argv" &&
 awk -v mode=run -v hook="$hook" -f "$SELF/workflow/derived-upstream-argv.awk" "$probe.argv" > "$probe.sites" || exit 2
 if awk -F '\t' '$1=="configure" || $1=="unresolved" {found=1} END{exit !found}' "$probe.sites";then exit 0;fi
 while IFS="$tab" read -r role line child;do
  [ "$role" = wrapper ] || continue
  child_status=0;wrapper_configures "$child" "$((depth+1))" "$probe.chain" || child_status=$?
  case "$child_status" in 0)exit 0;;1);;*)exit 2;;esac
 done < "$probe.sites"
 exit 1
)
inspect_workflow() {
 rm -f "$w/model"
 sh "$SELF/workflow/model.sh" read "$w/staged/$workflow" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$w/staged/$workflow" yaml &&
 awk -f "$SELF/workflow/derived-upstream-steps.awk" "$w/model" > "$w/steps" || return 2
 while IFS="$tab" read -r role step requirement location language body;do
  case "$role" in
   job)job=$step;checkout=different;derived=no;continue;;
   checkout)checkout=$requirement;derived=no;continue;;
   run);;
   *)return 2;;
  esac
  printf '%s' "$body" | sh "$SELF/format.sh" decode > "$w/body" || return 2
  project_argv "$w/body" run || return 2
  awk -f "$SELF/workflow/derived-upstream-order.awk" "$w/body" "$w/sites" > "$w/order" || return 2
  while IFS="$tab" read -r operation operand;do
   subject=$workflow:$job/$step
   case "$operation" in
    derive|unbound-derive)
     if [ "$checkout:$requirement:$location:$language:$operation" = same:required:root:shell:derive ];then
      derived=yes
     elif [ "$derived" = no ];then
      derived=unknown
     fi;;
    wrapper|unbound-wrapper)
     if [ "$derived" != yes ];then
      : > "$w/visited"
      wrapper_status=0;wrapper_configures "$operand" 0 "$w/visited" || wrapper_status=$?
      case "$wrapper_status" in
       0)
        result blocked "$subject" "tracked shell $operand can configure CMake without a verified earlier derivation" \
         'establish the derived root pin before invoking the configure wrapper';;
       1);;
       *)result blocked "$subject" 'a tracked wrapper chain could not establish configure order' 'use a complete source-bound derivation and configure sequence';;
      esac
     fi;;
    configure|unbound-configure)
     if [ "$checkout:$location:$language:$operation" != same:root:shell:configure ];then
      result blocked "$subject" 'the configure command could not be bound to the derived checkout root' 'use the same verified checkout for derivation and configure'
     elif [ "$derived" = unknown ];then
      result blocked "$subject" 'the earlier derivation is not bound to required success in this checkout' 'use a supported required call to the tracked hook before configuring'
     elif [ "$derived" = no ];then
      result fail "$subject" 'the same checkout has no required upstream derivation before CMake configure' 'run the tracked derivation hook successfully before configuring'
     fi;;
    *)return 2;;
   esac
  done < "$w/order"
 done < "$w/steps"
}
inspect_source() {
 if tracked UPSTREAM_VERSION;then
  result not-applicable UPSTREAM_VERSION 'the repository uses a tracked upstream pin' -
  return 0
 fi
 hook=
 for script in build/derive-upstream-version.sh scripts/derive-upstream-version.sh;do
  if tracked "$script";then hook=$script;break;fi
 done
 if [ -z "$hook" ];then
  if ! tracked INGREDIENTS.md;then
   result not-applicable . 'no tracked derived version declaration' -
   return 0
  fi
  sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/INGREDIENTS.md" &&
  sh "$SELF/../versioning.sh" --root "$w" > "$w/versioning" || return 2
  if awk -F '\t' '$2=="port" && ($3=="" || $3=="UPSTREAM_VERSION") {found=1} END{exit !found}' "$w/versioning";then
   result fail UPSTREAM_VERSION 'the declared port has no tracked derivation for its root pin' 'track the upstream pin or its root derivation hook'
  else
   result not-applicable . 'no tracked default upstream derivation was selected' -
  fi
  return 0
 fi
 status=0;inspect_hook || status=$?
 case "$status" in 0);;1)return 0;;*)return 2;;esac
 awk -F '\t' '
  $1=="subject" && $7=="tracked" {
   if($2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/)print "workflow\t" $2 "\t" $5
   else if($2~/[.]sh$/)print "wrapper\t" $2 "\t" $5
  }
 ' "$snapshot" > "$w/subjects" || return 2
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 while IFS="$tab" read -r role encoded digest;do
  [ "$role" = workflow ] || continue
  workflow=$(policy_decode_path "$encoded") || return 2
  if ! inspect_workflow;then
   result blocked "$workflow" 'native source inspection could not establish derivation order' 'restore supported workflow and shell source'
  fi
 done < "$w/subjects"
 [ -s "$w/results" ] || result pass "$hook" 'the tracked hook writes the derived root pin before supported product configure commands' -
}
if ! inspect_source;then
 result blocked . 'the tracked derivation or version inputs could not be verified' 'restore regular unchanged source and declarations'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
