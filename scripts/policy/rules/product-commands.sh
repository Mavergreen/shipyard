#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-launcher-only-test.sh and tests/policy-packager-shared-test.sh -- classify literal product commands and apply their scoped allowances.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
id=${1:-}
cmake_only=0; compiler=0
case "$id" in
 launcher-only)
  all_runners=0;deviation=shipyard-cmake-only
  repair='use the matching shipyard-cmake, shipyard-ctest or shipyard-cpack launcher';;
 packager-shared)
  all_runners=1;deviation=packager
  repair='use the shared portable packaging seam or declare an exact packager path with its reason and exit';;
 compiler-deviation)
  all_runners=0;compiler=1;deviation=apple-clang
  repair='use pinned clang22 or cite the exact apple-clang declaration with a reason and exit';;
 cmake-https-offline)
  all_runners=0;cmake_only=1
  repair='fetch the pinned source with a shared fetch helper and give CMake a local source path';;
 *)exit 2;;
esac
shift
root=;snapshot=;kind=auto
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-product-commands.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
. "$SELF/../deviation-reason.sh"
tab=$(printf '\t')
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
staged_deviations() {
 mkdir "$w/declarations" || return 2
 : > "$w/deviations" || return 2
 if [ -e "$root/INGREDIENTS.md" ] || [ -L "$root/INGREDIENTS.md" ];then
  sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/declarations/INGREDIENTS.md" || return 2
  sh "$SELF/../deviations.sh" "$w/declarations" > "$w/deviations" || return 2
 fi
 shipyard_deviation_facts < "$w/deviations" > "$w/facts"
}
shell_calls() {
 awk -v check="$id" -f "$SELF/../host-tools.awk" "$1" > "$w/calls"
}
workflow_calls() {
 sh "$SELF/workflow/model.sh" read "$1" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$1" yaml || return 2
 workflow_runners=$((all_runners || compiler))
 awk -v all_runners="$workflow_runners" -v include_composite="$workflow_runners" -f "$SELF/workflow/launcher-runs.awk" "$w/model" > "$w/steps" || return 2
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
  cmake)
   awk -v network="$cmake_only" -v compiler="$compiler" -f "$SELF/cmake-packager.awk" "$file" > "$w/cmake-tools" || return 2
   if [ "$cmake_only" = 1 ]; then
    cp "$w/cmake-tools" "$w/found"
   else
    awk '{print NR "\t" $0}' "$w/cmake-tools" > "$w/found"
   fi;;
 esac
}
report_downloads() {
 awk -F '\t' '$1=="https" && !seen[$2]++ {line=line (line==""?"":", ") $2} END{print line}' "$w/found" > "$w/https"
 IFS= read -r downloads < "$w/https"
 if [ -n "$downloads" ];then
  result fail "$path" "CMake requires an HTTPS downloader for $downloads" "$repair"
 elif grep -q '^unresolved[[:space:]]' "$w/found";then
  result blocked "$path" 'the download operand could resolve to HTTPS' "$repair"
 fi
}
compiler_override() {
 reason=$(awk -v path="$path" '$1=="apple-clang" && $2==path {
   sub(/^[^[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+/,"")
   reason=$0; matches++
 } END{if(matches==1)print reason}' "$w/deviations")
 commands=$(awk -F '\t' '!seen[$2]++ {out=out (out==""?"":", ") $2} END{print out}' "$w/found")
 if [ "$path" = Mavericks.cmake ] && [ "$commands" = RequireAppleClang ];then
  # spec: tests/policy-self-check-test.sh -- a source-bundled Shipyard can identify its own module without an origin.
  trusted_checkout=$(CDPATH='' cd "$SELF/../.." && pwd -P)
  if [ "$root" = "$trusted_checkout" ];then return 0;fi
  read_origin "$w/origin"
  origin_status=$origin_rc; origin_checked=yes
  if [ "$origin_status" = 0 ] && grep -qxF Mavergreen/shipyard "$w/origin";then return 0;fi
 fi
 if ! printf '%s\n' "$reason" | awk '
  {clause=match(tolower($0),/[.,;][[:space:]]*exit([[:space:]]*:[[:space:]]*|[[:space:]]+when[[:space:]]+)/)
   if(clause && substr($0,1,RSTART-1)~/[[:alnum:]]/ && substr($0,RSTART+RLENGTH)~/[[:alnum:]]/)found=1}
  END{exit !found}
 ';then
  result fail "$path" "explicit system compiler selection $commands lacks a scoped reason and exit" "$repair"
 elif ! APPLE_SCOPE="apple-clang:$path" awk '
  /^[[:space:]]*# (spec|platform):/ {
   marker=index($0,ENVIRON["APPLE_SCOPE"])
   if(marker > 1 && substr($0,marker-1,1)~/[[:space:]]/ &&
      substr($0,marker+length(ENVIRON["APPLE_SCOPE"]))~/^([[:space:]:]|$)/)found=1
  }
  END{exit !found}
 ' "$file";then
  result fail "$path" "explicit system compiler selection $commands must cite the scoped deviation in source" "$repair"
 else
  result exempt-with-record "$path" "$reason" 'retain the documented shared exit obligation'
 fi
}
origin_checked=no;origin_status=0
read_origin() {
 origin_rc=0
 sh "$SELF/git-read.sh" "$root" github-repository > "$1" 2> "$w/origin-error" || origin_rc=$?
}
grandfathered() {
 [ "$id" = packager-shared ] || return 1
 grandfather_file=$SELF/../conventions-grandfathered
 [ -f "$grandfather_file" ] || return 2
 if ! awk -v path="$path" '$1=="packager" && $3==path {known=1} END{exit !known}' "$grandfather_file";then
  return 1
 fi
 if [ "$origin_checked" = no ];then
  read_origin "$w/origin"
  origin_status=$origin_rc
  origin_checked=yes
 fi
 case "$origin_status" in 0);;1)return 1;;*)return 2;;esac
 IFS= read -r repository < "$w/origin" || return 2
 repo=${repository#*/}
 awk -v repo="$repo" -v path="$path" '
  $1=="packager" && $2==repo && $3==path && NF==3 {matched++}
  END{if(matched>1)exit 2;exit !matched}
 ' "$grandfather_file"
}
case "$kind" in auto|non-product|product);;*)exit 2;;esac
if [ "$kind" != product ];then
 result not-applicable . 'no declared product checkout context' -
elif ! sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored";then
 result blocked . 'authored source ownership is unavailable' 'restore verified tracked source ownership'
else
 awk -F '\t' -v packager="$all_runners" -v network="$cmake_only" -v compiler="$compiler" '
  $1=="subject" && $7=="tracked" && $2!~/^tests\// && (!(packager || network || compiler) || $2!~/^test\//) {
   if(network) {
    if($2~/[.]cmake$/ || $2~/(^|\/)CMakeLists[.]txt$/)print "cmake\t" $2 "\t" $5
   }
   else if($2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/ ||
      ((packager || compiler) && $2~/(^|\/)action[.]ya?ml$/))print "workflow\t" $2 "\t" $5
   else if($2~/[.]sh$/)print "shell\t" $2 "\t" $5
   else if((packager || compiler) && ($2~/[.]cmake$/ || $2~/(^|\/)CMakeLists[.]txt$/))print "cmake\t" $2 "\t" $5
  }
 ' "$w/authored" > "$w/subjects"
 if [ ! -s "$w/subjects" ];then
  result not-applicable . 'no applicable authored command source' -
 elif [ "$cmake_only" = 0 ] && ! staged_deviations;then
  result blocked INGREDIENTS.md 'command deviations cannot be verified' 'restore regular tracked declarations with a scope and reason'
 elif ! policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory";then
  result blocked . 'authored command source is unavailable or changed' 'restore unchanged regular tracked source'
 else
  while IFS="$tab" read -r source_kind encoded digest;do
   path=$(policy_decode_path "$encoded")
   file=$w/staged/$path
   rm -f "$w/model"
   if ! inspect > "$w/parser-out" 2> "$w/parser-error";then
    result blocked "$path" 'the native source reader could not establish command use' 'restore supported authored source and the complete native reader'
   elif [ "$cmake_only" = 1 ];then
    report_downloads
   elif [ "$compiler" = 1 ] && [ -s "$w/found" ];then
    compiler_override
   elif [ -s "$w/found" ];then
    reason=$(shipyard_deviation_reason "$w/facts" "$deviation" "$path")
    if [ -n "$reason" ];then
     result exempt-with-record "$path" "$reason" 'retain the declared review and exit obligation'
    else
     grandfather_status=0;grandfathered || grandfather_status=$?
     case "$grandfather_status" in
      0)result exempt-with-record "$path" 'exact reviewed legacy packager path for this repository' 'replace the native call with the shared portable packaging seam';;
      1)
       commands=$(awk -F '\t' '!seen[$2]++ {line=line (line==""?"":", ") $2} END{print line}' "$w/found")
       result fail "$path" "shipping source invokes the unwrapped command $commands" "$repair";;
      *)result blocked "$path" 'the grandfathered allowance could not be bound to this repository' 'restore an exact GitHub origin or use a scoped tracked deviation';;
     esac
    fi
   fi
  done < "$w/subjects"
  if [ ! -s "$w/results" ];then
   if [ "$cmake_only" = 1 ];then
    result pass . 'applicable CMake source has no HTTPS download operands' -
   else
    result pass . 'applicable authored source has no unwrapped tool invocations' -
   fi
  fi
 fi
fi
if [ "$origin_checked" = yes ];then
 read_origin "$w/origin-after"
 if [ "$origin_status" != "$origin_rc" ] || ! cmp -s "$w/origin" "$w/origin-after";then
  : > "$w/results"
  result blocked . 'repository identity changed during the legacy path check' 'recheck with a stable GitHub origin'
 fi
fi
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
 : > "$w/results"
 result blocked . 'source changed during command inspection' 'check a fresh complete source snapshot'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
