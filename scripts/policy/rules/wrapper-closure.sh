#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-wrapper-closure-test.sh -- check the actual source operands of test fixture copies.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
id=${1-}
[ "$id" = wrapper-closure ] || exit 2
shift
root=;snapshot=;kind=auto
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-wrapper-closure.XXXXXX");trap 'rm -rf "$w"' EXIT
. "$SELF/freeze-source-set.sh"
: > "$w/results"
tab=$(printf '\t')
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
inspect() {
 sh "$SELF/source-scope.sh" "$root" "$snapshot" --out "$w/authored" || return 2
 awk -F '\t' '$1=="subject" && $7=="tracked" && $2~/^build\/[^\/]+[.]sh$/ {print $2}' "$w/authored" > "$w/wrappers" || return 2
 [ -s "$w/wrappers" ] || return 0
 awk -F '\t' '$1=="subject" && $7=="tracked" && $2~/^tests?\/.+[.](sh|bash|bats)$/ {print "test\t" $2 "\t" $5}' "$w/authored" > "$w/subjects" || return 2
 policy_freeze_source_set "$root" "$w/subjects" "$w/staged" "$w/staged-inventory" || return 2
 while IFS="$tab" read -r source_kind encoded digest;do
  path=$(policy_decode_path "$encoded") || return 2
  awk -v check=wrapper-copy -f "$SELF/../host-tools.awk" "$w/staged/$path" > "$w/copies" || return 2
  awk -F '\t' '
   FILENAME==ARGV[1] {wrapper[$1]=1;next}
   NF<4 || $2!~/^[0-9]+$/ || $3!~/^[0-9]+$/ || $1!~/^(complete|partial|quoted|unresolved)$/ {bad=1;next}
   $1=="partial" && !($5 in wrapper) {next}
   {
    key=$2 SUBSEP $4
    line[key]=$3
    if($1=="complete")complete[key]=1
    else if($1=="unresolved")uncertain[key]=1
    else partial[key]=1
   }
   END {
    if(bad)exit 2
    for(key in line) {
     if(complete[key])print line[key] "\tpass"
     else if(partial[key])print line[key] "\tfail"
     else if(uncertain[key])print line[key] "\tblocked"
    }
   }
  ' "$w/wrappers" "$w/copies" > "$w/observed" || return 2
  sort -u "$w/observed" > "$w/ordered" || return 2
  while IFS="$tab" read -r line verdict;do
   case "$verdict" in
    pass)result pass "$path:$line" 'the test stages the complete build shell wrapper set' -;;
    fail)result fail "$path:$line" 'the fixture copy uses individual wrappers or a quoted glob' 'copy the complete build directory or expand build/*.sh into the fixture';;
    blocked)result blocked "$path:$line" 'the recursive copy may nest the wrappers inside the fixture build directory' 'copy build/. or expand build/*.sh into the intended directory';;
    *)return 2;;
   esac
  done < "$w/ordered"
 done < "$w/subjects"
}
case "$kind" in
 auto|non-product)result not-applicable . 'no declared product checkout context' -;;
 product)
  if ! inspect;then result blocked . 'fixture wrapper copies could not be inspected' 'restore authored test and wrapper source'
  elif [ ! -s "$w/results" ];then result not-applicable . 'no tracked build wrapper staging was observed in test source' -;fi;;
 *)exit 2;;
esac
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
 : > "$w/results"
 result blocked . 'source changed during test wrapper closure inspection' 'check a fresh complete source snapshot'
fi
printf 'schema\tshipyard-policy/v1\n';cat "$w/results";printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
