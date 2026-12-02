#!/bin/sh
# platform: host-agnostic
# spec: tests/test-plan-artifact-test.sh -- artifact readiness is bound to the source snapshot and actual file bytes.
set -eu
[ $# = 3 ] && [ -f "$1" ] && [ -r "$1" ] && [ ! -e "$3" ] && [ ! -L "$3" ] || exit 2
INPUT=$1; EXPECTED_SOURCE=$2; OUT=$3
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/artifact-bindings.XXXXXX")";finished=0
trap 'rc=$?; rm -rf "$w"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
LC_ALL=C tr -d '\000' < "$INPUT" > "$w/input" || exit 2
cmp -s "$INPUT" "$w/input" || exit 2
LC_ALL=C awk -F '\t' -v expected="$EXPECTED_SOURCE" '
 function field(s,t) {t=s;gsub(/%25|%09|%0A|%0D/,"",t);return t !~ /%|[\r\001-\010\013\014\016-\037]/}
 function hash(s) {return length(s)==64 && s !~ /[^a-f0-9]/}
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-artifact-bindings/v1")bad=1;next}
 {
  if(done) {bad=1;next}
  for(i=1;i<=NF;i++)if(!field($i))bad=1
  if($1=="end") {if(NF!=2 || $2 !~ /^[0-9]+$/ || $2+0!=n)bad=1;done=1;next}
  n++
  if($1=="identity") {if(NF!=3 || $2!="source-snapshot-sha256" || identity++ || $3!=expected)bad=1}
  else if($1=="artifact") {if(NF!=4 || $2 !~ /^[a-z][a-z0-9-]*$/ || names[$2]++ || !hash($4))bad=1;print $2 "\t" $3 "\t" $4;artifacts++}
  else bad=1
 }
 END {exit (bad || !done || identity!=1 || !artifacts) ? 2 : 0}
' "$w/input" > "$w/declarations" || exit 2
: > "$w/facts";tab="$(printf '\t')"
while IFS="$tab" read -r name encoded expected; do
 path="$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode)" || exit 2
 case "$path" in /*) ;; *) exit 2 ;; esac
 [ -f "$path" ] && [ ! -L "$path" ] && [ -r "$path" ] || exit 2
 shasum -a 256 < "$path" > "$w/hash" || exit 2
 read -r actual rest < "$w/hash" || exit 2
 [ "$actual" = "$expected" ] || exit 2
 printf '%s\t%s\t%s\n' "$name" "$expected" "$encoded" >> "$w/facts"
done < "$w/declarations"
cp "$w/facts" "$OUT" || exit 2
finished=1
