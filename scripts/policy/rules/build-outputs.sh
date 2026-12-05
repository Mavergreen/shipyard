#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-build-output-ignore-test.sh -- classify literal build outputs and query only tracked Git ignore rules.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
id=${1-}
case "$id" in build-output-ignored|build-outside-source);;*)exit 2;;esac
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-build-outputs.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
policy=$SELF; output_work=$w; outside_checkout=0
if [ "$id" = build-outside-source ];then outside_checkout=1;fi
. "$policy/build-output-reader.sh"
tab=$(printf '\t')
: > "$w/results"
: > "$w/paths"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
ignore_git() {
 env -i PATH="$PATH" HOME="$w" LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TEMPLATE_DIR="$w/template" \
  git -c core.excludesFile=/dev/null -c core.ignorecase=false -C "$w/git" "$@"
}
prepare_ignore() {
 mkdir "$w/git" "$w/template" || return 2
 ignore_git init -q || return 2
 awk -F '\t' '$1=="subject" && $7=="tracked" && $2~/(^|\/)[.]gitignore$/ {print $2}' "$snapshot" > "$w/ignore-files" || return 2
 while IFS= read -r encoded;do
  path=$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode) || return 2
  mkdir -p "$w/git/$(dirname "$path")" || return 2
  sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$encoded" "$w/git/$path" || return 2
 done < "$w/ignore-files"
}
inspect_sources() {
 awk -F '\t' '
  $1=="subject" && $7=="tracked" {
   if($2=="CMakePresets.json")print "presets\t" $2 "\t" $5
   else if($2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/)print "workflow\t" $2 "\t" $5
   else if($2~/[.]sh$/)print "shell\t" $2 "\t" $5
  }
 ' "$w/authored" > "$w/subjects" || return 2
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 while IFS="$tab" read -r source_kind encoded digest;do
  path=$(policy_decode_path "$encoded") || return 2
  file=$w/staged/$path
  rc=0
  case "$source_kind" in
   shell)policy_shell_outputs root "$file" || rc=$?;;
   workflow)policy_workflow_outputs "$file" > "$w/reader-out" 2> "$w/reader-error" || rc=$?;;
   presets)policy_preset_outputs "$file" > "$w/reader-out" 2> "$w/reader-error" || rc=$?;;
  esac
  if [ "$rc" != 0 ];then result blocked "$path" 'CMake build destinations could not be inspected' 'restore a complete native source reader';fi
 done < "$w/subjects"
}
if ! sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored";then
 result blocked . 'authored source ownership is unavailable' 'restore verified tracked source ownership'
elif ! inspect_sources;then
 result blocked . 'build source is unavailable or changed' 'restore unchanged regular tracked inputs'
else
 if [ "$id" = build-outside-source ];then
  SHIPYARD_OUTPUT_CHECKOUT=$root awk -v outside_checkout=1 -f "$SELF/build-output-paths.awk" "$w/paths" > "$w/resolved"
  awk -F '\t' '$1=="subject" && $3=="symlink" && $2~/(^|\/)build-(x86_64|arm64)$/ {print $2}' "$w/authored" > "$w/links"
  sh "$SELF/format.sh" decode < "$w/links" > "$w/decoded-links"
  sort -u "$w/resolved" "$w/decoded-links" > "$w/directories"
  while IFS= read -r directory;do
   result fail "$directory" 'the declared CMake build destination is inside the checkout' 'use an output directory on local storage outside the source tree'
  done < "$w/directories"
  if [ ! -s "$w/results" ];then
   result not-applicable . 'no source-local CMake build destination or build-directory link was declared' -
  fi
 else
  awk -f "$SELF/build-output-paths.awk" "$w/paths" > "$w/resolved"
  sort -u "$w/resolved" > "$w/directories"
  if [ -s "$w/directories" ];then
   if prepare_ignore;then
    while IFS= read -r directory;do
     rc=0
     if [ "$directory" = . ];then rc=1;else ignore_git check-ignore -q --no-index -- "$directory/" || rc=$?;fi
     case "$rc" in
      0)result pass "$directory" 'tracked Git ignore rules cover this build directory' -;;
      1)result fail "$directory" 'the checkout-relative build directory is exposed to staging' 'ignore the build directory in tracked Git rules';;
      *)result blocked "$directory" 'Git could not verify the tracked ignore rules' 'restore readable native Git and tracked ignore rules';;
     esac
    done < "$w/directories"
   else
    result blocked . 'tracked Git ignore rules are unavailable' 'restore regular unchanged ignore rules'
   fi
  elif [ ! -s "$w/results" ];then
   result not-applicable . 'no literal checkout-relative CMake build destination' -
  fi
 fi
fi
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
 : > "$w/results"
 result blocked . 'source changed during build output inspection' 'check a fresh complete source snapshot'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
