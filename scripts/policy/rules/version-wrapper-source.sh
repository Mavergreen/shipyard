#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-version-wrapper-test.sh -- freeze checkout version entrypoints and CMake resolver callsites without running product code.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1:-}" = version-wrapper ] || exit 2
shift
root=;snapshot=;kind=auto
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-version-wrapper.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
. "$SELF/root-preserving-locator.sh"
. "$SELF/derived-writer-proof.sh"
tab=$(printf '\t')
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\tversion-wrapper\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"; }

wrapper() {
 if ! sh -n "$w/staged/build/version.sh" > "$w/error" 2>&1;then
  result fail build/version.sh 'the tracked version wrapper is not valid shell' 'restore the canonical shared wrapper';return
 fi
 canonical=0
 if [ -f "$w/staged/build/msc.sh" ];then
  if shipyard_root_preserving_locator "$w/staged/build/msc.sh";then canonical=1;fi
 fi
 hook_bound=0
 if [ -f "$w/staged/build/derive-upstream-version.sh" ] &&
    shipyard_derived_writer_proof "$w/staged/build/derive-upstream-version.sh" "$w/staged/build/msc.sh" "$w/writer" > "$w/hook-state";then
  hook_bound=1
 fi
 awk -v kind=version -v version_wrapper=1 -v canonical="$canonical" -v hook_bound="$hook_bound" \
  -f "$SELF/build-root-source.awk" "$w/staged/build/version.sh" > "$w/wrapper" || return 2
 IFS="$tab" read -r verdict reason < "$w/wrapper" || return 2
 case "$verdict" in pass)remedy=-;;fail|blocked)remedy='restore the rooted shared version wrapper and tracked locator';;*)return 2;;esac
 result "$verdict" build/version.sh "$reason" "$remedy"
}
inspect() {
 sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored" || return 2
 awk -F '\t' '
  $1=="subject" && $7=="tracked" && $2!~/(^|\/)tests?\// {
   if($2=="build/version.sh" || $2=="build/msc.sh" || $2=="build/derive-upstream-version.sh")kind="wrapper"
   else if($2~/[.]cmake$/ || $2~/(^|\/)CMakeLists[.]txt$/)kind="cmake"
   else next
   print kind "\t" $2 "\t" $5
  }
 ' "$w/authored" > "$w/subjects" || return 2
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 wrapper_found=0
 if [ -f "$w/staged/build/version.sh" ];then wrapper_found=1;wrapper || return 2;fi
 : > "$w/cmake"
 while IFS="$tab" read -r source_kind encoded digest;do
  [ "$source_kind" = cmake ] || continue
  path=$(policy_decode_path "$encoded") || return 2
  awk -v version_source=1 -f "$SELF/cmake-packager.awk" "$w/staged/$path" > "$w/operands" || return 2
  ENCODED_PATH=$encoded awk 'BEGIN{FS=OFS="\t"} {print $0,ENVIRON["ENCODED_PATH"]}' "$w/operands" >> "$w/cmake" || return 2
 done < "$w/subjects"
 cmake_consumer=0
 if awk -F '\t' '$1=="consumer" {found=1} END{exit !found}' "$w/cmake";then cmake_consumer=1;fi
 if [ "$wrapper_found:$cmake_consumer" = 0:0 ];then return 0;fi
 while IFS="$tab" read -r observation line encoded;do
  path=$(policy_decode_path "$encoded") || return 2
  case "$observation" in
   consumer) ;;
   resolver)
    if [ "$cmake_consumer" = 1 ];then
     result pass "$path:$line" 'CMake calls the shared build version resolver' -
    else
     result blocked "$path:$line" 'CMake does not bind the build version resolver to Shipyard' 'load the package with find_package(MavericksShipyard)'
    fi;;
   shadow)result fail "$path:$line" 'CMake defines a product-local replacement for the shared version resolver' 'remove the replacement and load find_package(MavericksShipyard)';;
   direct)result fail "$path:$line" 'CMake reads the generated VERSION directly' 'use mavericks_resolve_version from find_package(MavericksShipyard)';;
   unresolved)result blocked "$path:$line" 'CMake VERSION location cannot be resolved to its source' 'use mavericks_resolve_version instead of reading the build version file';;
   *)return 2;;
  esac
 done < "$w/cmake"
}
if [ "$kind" != product ];then
 result not-applicable . 'no declared product checkout context' -
elif ! inspect;then
 : > "$w/results"
 result blocked . 'the version entrypoint or native CMake sources could not be verified' 'restore unchanged supported source'
elif [ ! -s "$w/results" ];then
 result not-applicable . 'no tracked shared version wrapper or CMake resolver usage was observed' -
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
