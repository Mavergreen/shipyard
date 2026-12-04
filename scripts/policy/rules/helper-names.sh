#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-shell-helper-names-test.sh -- inspect shared aliases at command positions without executing authored scripts.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = shell-helper-names ] || exit 2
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
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-helper-names.XXXXXX");trap 'rm -rf "$w"' EXIT
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\tshell-helper-names\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"; }
if ! sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored";then
 result blocked . 'authored source ownership is unavailable' 'restore verified tracked source ownership'
else
 awk -F '\t' '$1=="subject" && $7=="tracked" && ($2~/[.](sh|bash|bats)$/ || $4=="755") {print $2 "\t" $3}' "$w/authored" > "$w/subjects"
 tab=$(printf '\t');inspected=0
 while IFS="$tab" read -r encoded type;do
  path=$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode)
  file=$root/$path
  if [ "$type" != file ] || [ ! -f "$file" ] || [ -L "$file" ];then
   result blocked "$path" 'shell candidate is not a regular tracked file' 'restore source-bound shell inputs'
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
   result not-applicable . 'no tracked authored shell scripts' '-'
  else
   result pass . "no removed shared aliases in $inspected tracked authored shell scripts" '-'
  fi
 fi
 mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
 set -- --root "$root" --out "$w/current"
 case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
 if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
  : > "$w/results"
  result blocked . 'source changed during shell command inspection' 'check a fresh complete source snapshot'
 fi
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
