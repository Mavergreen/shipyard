#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-renovate-path-test.sh -- shared legacy config-location policy accounts for every tracked filename, with frozen declaration evidence and no candidate-code execution.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = renovate-path ] || exit 2
id=$1;shift
root=;snapshot=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-renovate.XXXXXX");finished=0
trap 'rc=$?;rm -rf "$w";if [ "$rc" = 0 ] && [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
: > "$w/rows"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/rows"; }
complete() { printf 'schema\tshipyard-policy/v1\n';cat "$w/rows";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/rows")";finished=1; }
awk -F '\t' '
 BEGIN{split("renovate.json renovate.json5 .renovaterc .renovaterc.json .renovaterc.json5 .github/renovate.json .github/renovate.json5 .gitlab/renovate.json .gitlab/renovate.json5",paths," ");for(i in paths)config[paths[i]]=1}
 $1=="subject" && $7=="tracked" && ($2 in config) {print $2 "\t" $3}
' "$snapshot" > "$w/subjects"
if [ ! -s "$w/subjects" ];then
 result not-applicable . 'no tracked Renovate config filenames in this source snapshot' '-';complete;exit 0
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
 if [ "$path" = .github/renovate.json ];then
  if [ "$type" = file ];then
   result pass "$path" 'tracked config location is canonical; contents have separate obligations' '-'
  else
   result blocked "$path" 'canonical config is not regular source' 'replace the link or unsupported source with the tracked config file'
  fi
 else
  reason=$(shipyard_deviation_reason "$w/facts" renovate-path "$path")
  if [ -n "$reason" ];then
   result exempt-with-record "$path" "$reason" 'retain the declared review and exit obligation'
  else
   result fail "$path" 'tracked Renovate config is outside the canonical location' "move $path to .github/renovate.json; merge with an existing canonical file instead of leaving duplicate configs"
  fi
 fi
done < "$w/subjects"
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
case "$mode" in
 git)sh "$SELF/snapshot.sh" --root "$root" --out "$w/current";;
 export)sh "$SELF/snapshot.sh" --root "$root" --export-manifest "$snapshot" --out "$w/current";;
 *)exit 2;;
esac
if ! cmp -s "$snapshot" "$w/current";then
 result blocked . 'source changed during config-location inspection' 'check a fresh complete source snapshot'
fi
complete
