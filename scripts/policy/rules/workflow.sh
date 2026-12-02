#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-workflow-syntax-test.sh -- executable workflow syntax enforcement uses the sole native reader for complete tracked and candidate subjects.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
[ "${1:-}" = workflow-duplicate-keys ] || exit 2
id=$1;shift
root=;snapshot=;kind=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-syntax.XXXXXX");trap 'rm -rf "$w"' EXIT
: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode;}
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$2" "$(field "$3")" "$(field "$4")" >> "$w/results";}
awk -F '\t' '$1=="subject" && $2~/^[.]github\/workflows\/[^\/]+[.](yml|yaml)$/ {print $2 "\t" $3}' "$snapshot" > "$w/subjects"
n=0;tab=$(printf '\t')
while IFS="$tab" read -r path type;do
 n=$((n+1))
 if [ "$type" != file ];then
  result blocked "$path" 'workflow source is not a regular file' 'replace the workflow link with supported regular source';continue
 fi
 if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$path" "$w/source" --allow-candidate;then
  result blocked "$path" 'workflow source is unavailable or changed' 'restore the complete source snapshot';continue
 fi
 if sh "$SELF/workflow/model.sh" read "$w/source" --out "$w/model" > "$w/out" 2> "$w/error";then
  result pass "$path" 'strict native YAML parse rejects duplicate keys' '-'
 else
  result blocked "$path" "$(cat "$w/error")" 'remove duplicate keys or unsupported YAML syntax; the native reader must complete'
 fi
 rm -f "$w/source" "$w/model"
done < "$w/subjects"
[ "$n" != 0 ] || result not-applicable . 'no workflow YAML subjects in this source snapshot' '-'
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
case "$mode" in
 git)sh "$SELF/snapshot.sh" --root "$root" --out "$w/current";;
 export)sh "$SELF/snapshot.sh" --root "$root" --export-manifest "$snapshot" --out "$w/current";;
 *)exit 2;;
esac
if ! cmp -s "$snapshot" "$w/current";then result blocked . 'source changed during workflow syntax inspection' 'check a fresh complete source snapshot';fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
