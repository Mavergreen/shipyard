#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-build-output-ignore-test.sh -- classify literal build outputs and query only tracked Git ignore rules.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = build-output-ignored ] || exit 2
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
tab=$(printf '\t')
: > "$w/results"
: > "$w/paths"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\tbuild-output-ignored\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
shell_outputs() {
 awk -v check=cmake-build-output -f "$SELF/../host-tools.awk" "$2" > "$w/arguments" || return 2
 awk -v cwd="$1" '{print cwd "\t" $0}' "$w/arguments" >> "$w/paths"
}
workflow_outputs() {
 sh "$SELF/workflow/model.sh" read "$1" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$1" yaml || return 2
 awk -v build_outputs=1 -f "$SELF/workflow/wrapper-invocations.awk" "$w/model" > "$w/steps" || return 2
 while IFS="$tab" read -r cwd command;do
  printf '%s' "$command" | sh "$SELF/format.sh" decode > "$w/command" || return 2
  shell_outputs "$cwd" "$w/command" || return 2
 done < "$w/steps"
}
preset_outputs() {
 sh "$SELF/structured/read.sh" read-json "$1" --out "$w/model" &&
 sh "$SELF/structured/bind-source.sh" "$w/model" "$1" json || return 2
 awk -F '\t' '
  $2~/^[$]\/configurePresets\/[0-9]+\/binaryDir$/ {
   if($1=="scalar" && $3=="string") print "root\t" $4
   else bad=1
  }
  END{exit bad?2:0}
 ' "$w/model" >> "$w/paths"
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
decode_path() {
 case "$1" in *%*)printf '%s' "$1" | sh "$SELF/format.sh" decode;;*)printf '%s\n' "$1";;esac
}
freeze_sources() {
 [ -s "$w/subjects" ] || return 0
 mkdir "$w/staged" || return 2
 last_parent=.
 while IFS="$tab" read -r source_kind encoded digest;do
  path=$(decode_path "$encoded") || return 2
  parent=${path%/*};[ "$parent" != "$path" ] || parent=.
  if [ "$parent" != "$last_parent" ];then
   mkdir -p "$w/staged/$parent" || return 2
   last_parent=$parent
  fi
  [ -f "$root/$path" ] && [ ! -L "$root/$path" ] && cp "$root/$path" "$w/staged/$path" || return 2
 done < "$w/subjects"
 sh "$SELF/snapshot.sh" --root "$w/staged" --tree --out "$w/staged-inventory" || return 2
 awk -F '\t' '
  FILENAME==ARGV[1] {expected[$2]=$3;next}
  $1=="subject" {
   if($3!="file" || !($2 in expected) || expected[$2]!=$5)bad=1
   delete expected[$2]
  }
  END {for(path in expected)bad=1;exit bad?2:0}
 ' "$w/subjects" "$w/staged-inventory"
}
inspect_sources() {
 awk -F '\t' '
  $1=="subject" && $7=="tracked" {
   if($2=="CMakePresets.json")print "presets\t" $2 "\t" $5
   else if($2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/)print "workflow\t" $2 "\t" $5
   else if($2~/[.]sh$/)print "shell\t" $2 "\t" $5
  }
 ' "$w/authored" > "$w/subjects" || return 2
 freeze_sources || return 2
 while IFS="$tab" read -r source_kind encoded digest;do
  rm -f "$w/model" || return 2
  path=$(decode_path "$encoded") || return 2
  file=$w/staged/$path
  rc=0
  case "$source_kind" in
   shell)shell_outputs root "$file" || rc=$?;;
   workflow)workflow_outputs "$file" > "$w/reader-out" 2> "$w/reader-error" || rc=$?;;
   presets)preset_outputs "$file" > "$w/reader-out" 2> "$w/reader-error" || rc=$?;;
  esac
  if [ "$rc" != 0 ];then result blocked "$path" 'CMake build destinations could not be inspected' 'restore a complete native source reader';fi
 done < "$w/subjects"
}
if ! sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored";then
 result blocked . 'authored source ownership is unavailable' 'restore verified tracked source ownership'
elif ! inspect_sources;then
 result blocked . 'build source is unavailable or changed' 'restore unchanged regular tracked inputs'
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
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
 : > "$w/results"
 result blocked . 'source changed during build output inspection' 'check a fresh complete source snapshot'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
