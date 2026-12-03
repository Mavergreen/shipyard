#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-msc-template-test.sh -- inspect frozen tracked discovery copies against shipped canonical data; preserve the shared deviation grammar without executing candidate scripts.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = msc-template ] || exit 2
id=$1;shift
root=;snapshot=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-templates.XXXXXX");finished=0
trap 'rc=$?;rm -rf "$w";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
: > "$w/rows"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/rows"; }
complete() { printf 'schema\tshipyard-policy/v1\n';cat "$w/rows";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/rows")";finished=1; }
template=$SELF/../templates/msc.sh
if [ ! -f "$template" ] || [ -L "$template" ] || ! cp "$template" "$w/template";then
 result blocked . 'canonical shared discovery template is unavailable' 'restore the complete installed Shipyard scripts tree';complete;exit 0
fi
awk -F '\t' '$1=="subject" && $7=="tracked" && ($2=="msc.sh" || $2=="build/msc.sh") {print $2 "\t" $3}' "$snapshot" > "$w/subjects"
if [ ! -s "$w/subjects" ];then
 result not-applicable . 'no tracked discovery copies in this source snapshot' '-';complete;exit 0
fi
mkdir "$w/declarations"
: > "$w/deviations"
if [ -e "$root/INGREDIENTS.md" ] || [ -L "$root/INGREDIENTS.md" ];then
 if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/declarations/INGREDIENTS.md";then
  result blocked INGREDIENTS.md 'deviation declarations are not unchanged regular tracked source' 'restore the source-bound ingredient declarations';complete;exit 0
 fi
 if ! sh "$SELF/../deviations.sh" "$w/declarations" > "$w/deviations";then
  result blocked INGREDIENTS.md 'shared deviation parser refused the declarations' 'give each declaration its valid scope and nonempty reason';complete;exit 0
 fi
fi
. "$SELF/../deviation-reason.sh"
shipyard_deviation_facts < "$w/deviations" > "$w/facts"
tab=$(printf '\t')
while IFS="$tab" read -r path type;do
 if [ "$type" != file ] || ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/source";then
  result blocked "$path" 'discovery copy is unavailable, changed, or not regular source' 'restore the source-bound regular discovery copy';continue
 fi
 reason=$(shipyard_deviation_reason "$w/facts" msc-template "$path")
 if [ -n "$reason" ];then
  result exempt-with-record "$path" "$reason" 'retain the declared review and exit obligation'
 else
  rc=0;cmp "$w/template" "$w/source" > "$w/difference" 2>&1 || rc=$?
  case "$rc" in
   0) result pass "$path" 'discovery copy equals the canonical shared template byte for byte' '-' ;;
   1) result fail "$path" "discovery copy differs: $(cat "$w/difference")" "copy the shared scripts/templates/msc.sh to $path; change the shared template instead of a local copy" ;;
   *) result blocked "$path" 'cannot compare discovery bytes' 'restore readable source and canonical template data' ;;
  esac
 fi
 rm -f "$w/source"
done < "$w/subjects"
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
case "$mode" in
 git)sh "$SELF/snapshot.sh" --root "$root" --out "$w/current";;
 export)sh "$SELF/snapshot.sh" --root "$root" --export-manifest "$snapshot" --out "$w/current";;
 *)exit 2;;
esac
if ! cmp -s "$snapshot" "$w/current" || ! cmp -s "$w/template" "$template";then
 result blocked . 'source or canonical discovery data changed during inspection' 'check a fresh complete source snapshot'
fi
complete
