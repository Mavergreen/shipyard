#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-preset-roots-test.sh -- inspect frozen CMake preset declarations without configuring or running product code.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = preset-root-derived ] || exit 2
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
path=mavericks-presets.json
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\tpreset-root-derived\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"; }
if ! awk -F '\t' '$1=="subject" && ($2=="mavericks-presets.json" || $2=="MavericksToolchain.cmake") && $7=="tracked" {found=1} END{exit !found}' "$snapshot";then
 result not-applicable . 'no tracked shared preset source' '-'
elif ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/presets";then
 result blocked "$path" 'shared preset declarations are unavailable or changed' 'restore regular tracked shared preset source'
elif ! sh "$SELF/structured/read.sh" read-json "$w/presets" --out "$w/model" > "$w/output" 2> "$w/error" ||
     ! sh "$SELF/structured/bind-source.sh" "$w/model" "$w/presets" json 2>> "$w/error";then
 result blocked "$path" "shared presets cannot be parsed as complete unchanged JSON: $(cat "$w/error")" 'restore supported source-bound JSON'
else
 if awk -f "$SELF/preset-roots.awk" "$w/model" > "$w/rows" &&
    awk -F '\t' 'NF!=3 || $2!~/^(pass|fail|blocked)$/ || $3=="" || seen[$1]++ {bad=1} END{exit bad || NR!=2 || !seen["macos-arm64"] || !seen["mavericks-x86_64"]}' "$w/rows";then
  tab=$(printf '\t')
  while IFS="$tab" read -r name verdict reason;do
   if [ "$verdict" = pass ];then remedy=-;else remedy='restore the caller-rooted hidden preset';fi
   result "$verdict" "$path:$name" "$reason" "$remedy"
  done < "$w/rows"
 else
  result blocked "$path" 'shared preset inspection did not complete' 'restore the complete native preset checker'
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
