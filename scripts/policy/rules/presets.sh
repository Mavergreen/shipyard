#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-preset-roots-test.sh -- inspect frozen CMake preset declarations without configuring or running product code.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
id=${1-}
case "$id" in
 preset-root-derived)path=mavericks-presets.json;checker=preset-roots.awk;;
 consumer-preset-inheritance)path=CMakePresets.json;checker=consumer-presets.awk;;
 *)exit 2;;
esac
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
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-preset-roots.XXXXXX");trap 'rm -rf "$w"' EXIT
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"; }
if ! awk -F '\t' -v path="$path" -v id="$id" '
 $1=="subject" && ($2==path || (id=="preset-root-derived" && $2=="MavericksToolchain.cmake")) && $7=="tracked" {found=1}
 END{exit !found}
' "$snapshot";then
 result not-applicable . 'no tracked preset source for this contract' '-'
elif ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/presets";then
 result blocked "$path" 'preset declarations are unavailable or changed' 'restore regular tracked preset source'
elif ! sh "$SELF/structured/read.sh" read-json "$w/presets" --out "$w/model" > "$w/output" 2> "$w/error" ||
     ! sh "$SELF/structured/bind-source.sh" "$w/model" "$w/presets" json 2>> "$w/error";then
 result blocked "$path" "presets cannot be parsed as complete unchanged JSON: $(cat "$w/error")" 'restore supported source-bound JSON'
else
 if awk -f "$SELF/presets-model.awk" -f "$SELF/$checker" "$w/model" > "$w/rows" &&
    awk -F '\t' -v rule="$id" '
     NF!=3 || $2!~/^(pass|fail|blocked|not-applicable)$/ || $3=="" || seen[$1]++ {bad=1}
     $1=="." && $2!="not-applicable" {bad=1}
     END{
      if(rule=="preset-root-derived")exit bad || NR!=2 || !seen["macos-arm64"] || !seen["mavericks-x86_64"]
      exit bad || NR<1 || NR>2 || (seen["."] && NR!=1)
     }
    ' "$w/rows";then
  tab=$(printf '\t')
  while IFS="$tab" read -r name verdict reason;do
   case "$verdict" in
    pass|not-applicable)remedy=-;;
    *)if [ "$id" = preset-root-derived ];then remedy='restore the caller-rooted hidden preset'
      else remedy='inherit the matching installed Shipyard target without a binary directory or root override';fi ;;
   esac
   if [ "$name" = . ];then subject=$path;else subject=$path:$name;fi
   result "$verdict" "$subject" "$reason" "$remedy"
  done < "$w/rows"
 else
  result blocked "$path" 'preset inspection did not complete' 'restore the complete native preset checker'
 fi
 mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
 set -- --root "$root" --out "$w/current"
 case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
 if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
  : > "$w/results"
  result blocked "$path" 'source changed during preset inspection' 'check a fresh complete snapshot'
 fi
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
