#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-root-derived-test.sh -- inspect rooted build and version startup using frozen tracked source.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = root-derived ] || exit 2
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-root-derived.XXXXXX");trap 'rm -rf "$w"' EXIT
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\troot-derived\t%s\t%s\t%s\t%s\n' "$1" "$2" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
awk -F '\t' '$1=="subject" && $7=="tracked" && ($2=="build/version.sh" || $2=="build/build.sh") {print $2}' "$snapshot" > "$w/entries"
if [ -s "$w/entries" ];then
 canonical=0
 if sh "$SELF/freeze-input.sh" "$root" "$snapshot" build/msc.sh "$w/msc";then
  if cmp -s "$w/msc" "$SELF/../templates/msc.sh";then
   canonical=1
  else
   # spec: scripts/policy/explain/root-derived.md -- the former shared locator leaves both root bindings intact.
   if shasum -a 256 < "$w/msc" > "$w/msc-digest" &&
      read -r digest rest < "$w/msc-digest" &&
      [ "$digest" = 31f2236e301c132994151d3c93768c63965c355e91b4b72809e81fd9caf61308 ];then
    canonical=1
   fi
  fi
 fi
 tab=$(printf '\t')
 while IFS= read -r entry;do
  case "$entry" in build/build.sh)role=build;;build/version.sh)role=version;;*)exit 2;;esac
  rm -f "$w/entry"
  if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$entry" "$w/entry" ||
     ! sh -n "$w/entry" >/dev/null 2>&1 ||
     ! awk -v kind="$role" -v canonical="$canonical" -f "$SELF/build-root-source.awk" "$w/entry" > "$w/row" ||
     ! IFS="$tab" read -r verdict reason < "$w/row";then
   result blocked "$entry" 'the tracked entrypoint could not be inspected' 'restore complete regular startup source';continue
  fi
  case "$verdict" in
   pass|not-applicable)remedy=-;;
   fail|blocked)remedy='derive the checkout root from the script location before sourcing or calling the shared helper';;
   *)exit 2;;
  esac
  result "$verdict" "$entry" "$reason" "$remedy"
 done < "$w/entries"
else
 result not-applicable . 'no tracked build startup or version wrapper was observed' -
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
