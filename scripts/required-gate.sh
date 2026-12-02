#!/bin/sh
# platform: host-agnostic
#   usage: NEEDS_JSON='<toJSON(needs)>' required-gate.sh
#          Exit 0 for success/skipped; 1 names failed dependencies; 2 means invalid or empty input.
# spec: tests/required-gate.bats and tests/required-gate-native-test.sh -- the same native gate runs locally and in CI; duplicate JSON keys cannot erase a failure.
set -eu
LC_ALL=C;export LC_ALL
[ $# = 0 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/required-gate.XXXXXX");trap 'rm -rf "$w"' EXIT
printf '%s' "${NEEDS_JSON:-}" > "$w/input"
if ! sh "$SELF/policy/structured/read.sh" read-json "$w/input" --out "$w/model" > "$w/read.out" 2> "$w/read.error";then
 printf '::error::required-gate: NEEDS_JSON is not supported valid JSON\n'
 cat "$w/read.error" >&2
 exit 2
fi
awk -f "$SELF/policy/structured/validate.awk" "$w/model" || exit 2
awk -F '\t' '
 function invalid(message) {print "::error::required-gate: " message;exit 2}
 $1~/^(map|list|scalar)$/ {
  path=$2;kind[path]=$1;type[path]=$3;value[path]=$4
  n=split(path,parts,"/")
  if(n==2) {jobs[count++]=parts[2];if(parts[2]!~/^[A-Za-z_][A-Za-z_0-9-]*$/ || $1!="map")bad_job=1}
 }
 END {
  if(kind["$"]!="map")invalid("NEEDS_JSON must be a JSON object keyed by job")
  if(!count)invalid("the gate needs nothing -- wire every other job into needs:")
  if(bad_job)invalid("every dependency must have a valid job identity and an object value")
  for(i=0;i<count;i++) {
   job=jobs[i];path="$/" job "/result";present=(path in kind)
   if(kind[path]=="scalar" && type[path]=="string" && value[path]~/^(success|skipped)$/)continue
   result=(!present || type[path]=="null"?"no result":(kind[path]=="scalar"?value[path]:"invalid result"))
   print "::error::" job " " result;failed=1
  }
  exit failed?1:0
 }
' "$w/model"
