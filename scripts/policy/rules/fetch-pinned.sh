#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-fetch-pinned-test.sh -- check frozen build fetch sites and bind a scoped exception to its source path.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = fetch-pinned ] || exit 2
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
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-fetch-pins.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
. "$SELF/../deviation-reason.sh"
tab=$(printf '\t')
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\tfetch-pinned\t%s\t%s\t%s\t%s\n' "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
declarations() {
 : > "$w/deviations" || return 2
 if awk -F '\t' '$1=="subject" && $2=="INGREDIENTS.md" && $7=="tracked" {found=1} END{exit !found}' "$snapshot";then
  sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/INGREDIENTS.md" &&
  sh "$SELF/../deviations.sh" "$w" > "$w/deviations" || return 2
 fi
 shipyard_deviation_facts < "$w/deviations" > "$w/facts"
}
verify() {
 sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored" || return 2
 awk -F '\t' '
  $1=="subject" && $7=="tracked" &&
   ($2~/[.](sh|bash|bats|ya?ml|cmake)$/ || $2~/(^|\/)CMakeLists[.]txt$/ || $2~/(^|\/)Dockerfile[^\/]*$/) {
   print "fetch\t" $2 "\t" $5
  }
 ' "$w/authored" > "$w/subjects" || return 2
 if [ ! -s "$w/subjects" ];then result not-applicable . 'no tracked build or test fetch source was observed' -;return 0;fi
 declarations && policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 while IFS="$tab" read -r role encoded digest;do
  path=$(policy_decode_path "$encoded") || return 2
  if ! sh "$SELF/fetch-source.sh" "$path" "$w/staged/$path" > "$w/hits" 2> "$w/error";then
   result blocked "$path" 'the native reader could not inspect this build or test fetch source' 'restore supported complete source'
   continue
  fi
  if [ ! -s "$w/hits" ];then continue;fi
  reason=$(shipyard_deviation_reason "$w/facts" unpinned "$path")
  if [ -n "$reason" ];then
   result exempt-with-record "$path" "$reason" 'retain the scoped review obligation'
  else
   while IFS="$tab" read -r line finding;do
    result fail "$path:$line" "$finding" 'fetch an explicit pin or record a scoped unpinned deviation with its reason and review condition'
   done < "$w/hits"
  fi
 done < "$w/subjects"
 if [ ! -s "$w/results" ];then result pass . 'tracked build and test source uses explicit fetch operands' -;fi
}
if [ "$kind" = non-product ];then
 result not-applicable . 'no declared product checkout context' -
elif ! verify;then
 result blocked . 'the tracked fetch source or scoped declarations could not be frozen' 'restore regular tracked inputs'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
