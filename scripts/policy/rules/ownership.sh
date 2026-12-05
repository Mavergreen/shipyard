#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-vendored-immutability-test.sh -- report the shared immutable ownership proof against a fresh checkout or export.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
id=${1-}
case "$id" in vendored-tree-declaration|vendored-tree-immutable|vendored-tree-scan-exclusion);;*)exit 2;;esac
shift
root=;snapshot=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-vendored-ownership.XXXXXX")
trap 'rm -rf "$w"' EXIT
cp "$snapshot" "$w/source"
sh "$SELF/format.sh" validate "$w/source" || exit 2

result() {
 printf 'schema\tshipyard-policy/v1\nresult\t%s\t%s\tINGREDIENTS.md\t%s\t%s\nend\t1\n' "$id" "$@"
}
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$w/source")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$w/source";;*)exit 2;;esac
if [ "$id" = vendored-tree-declaration ];then
 if ! sh "$SELF/source-scope.sh" "$root" "$w/source" --check-declarations > "$w/declared" ||
    ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$w/source" "$w/current";then
  result blocked 'declared vendored ownership could not be bound to unchanged source' 'restore the tracked declaration and component pin'
 elif [ ! -s "$w/declared" ];then
  result not-applicable 'no vendored tree declarations are present' -
 else
  printf 'schema\tshipyard-policy/v1\n'
  tab=$(printf '\t')
  while IFS="$tab" read -r encoded verdict reason;do
   case "$verdict" in pass)remedy=-;;fail|blocked)remedy='restore the declared tracked directory and supported component pin';;*)exit 2;;esac
   printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$verdict" "$encoded" "$reason" "$remedy"
  done < "$w/declared"
  printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/declared")"
 fi
elif ! sh "$SELF/source-scope.sh" "$root" "$w/source" --out "$w/authored" ||
     ! sh "$SELF/format.sh" validate "$w/authored";then
 result blocked 'vendored tree ownership could not be verified' 'restore complete tracked trees and matching supported component pins'
elif [ "$id" = vendored-tree-scan-exclusion ] && cmp -s "$w/source" "$w/authored";then
 result not-applicable 'no vendored scopes were excluded from the captured source' '-'
elif ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$w/source" "$w/current";then
 result blocked 'checkout source changed during ownership inspection' 'inspect a fresh complete source snapshot'
elif excluded=$(awk -F '\t' '
 $1=="end" {next}
 FILENAME==ARGV[1] {rows[$0]++;type[$0]=$1;next}
 {if(rows[$0]<1)bad=1;else rows[$0]--}
 END {
  for(row in rows)if(rows[row]) {
   if(type[row]=="subject")excluded+=rows[row]
   else if(type[row]!="index-diff")bad=1
  }
  if(bad)exit 2
  print excluded+0
 }
' "$w/source" "$w/authored");then
 if [ "$excluded" = 0 ];then
  result not-applicable 'no vendored tree declarations are present' '-'
 elif [ "$id" = vendored-tree-scan-exclusion ];then
  result pass 'the shared filter excluded only declarations with verified vendored ownership' '-'
 else
  result pass 'declared vendored trees match tracked component pins and complete measured subjects' '-'
 fi
else
 result blocked 'owned source evidence is incomplete or inconsistent' 'restore the complete shared source ownership checker'
fi
