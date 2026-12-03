#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-equivalence-result-test.sh -- validate complete native batch observations and their captured process status; recorded input paths are data, never commands or fresh input proof.
set -eu
[ $# = 3 ] || exit 2
pairs=$1;observations=$2;status=$3
case "$status" in 0|1);;*)exit 2;;esac
for input in "$pairs" "$observations";do [ -f "$input" ] && [ ! -L "$input" ] && [ -r "$input" ] || exit 2;done
w=$(mktemp -d "${TMPDIR:-/tmp}/equivalence-result.XXXXXX")
trap 'rc=$?;rm -rf "$w";exit "$rc"' EXIT
cp "$pairs" "$w/pairs";cp "$observations" "$w/observations"
for input in pairs observations;do
 LC_ALL=C tr -d '\000' < "$w/$input" > "$w/filtered" || exit 2
 cmp -s "$w/$input" "$w/filtered" || exit 2
done
shasum -a 256 < "$w/pairs" > "$w/hash" || exit 2
read -r digest rest < "$w/hash" || exit 2
[ "${#digest}" = 64 ] || exit 2
case "$digest" in *[!a-f0-9]*)exit 2;;esac
LC_ALL=C awk -F '\t' -v digest="$digest" -v status="$status" '
 function count(s){return s~/^[0-9]+$/ && length(s)<=10 && s+0<=2147483647}
 function field(s,t){t=s;gsub(/%25/,"",t);return s!="" && t!~/%|[\r\001-\037]/}
 FILENAME==ARGV[1] {
  if(FNR==1){if(NF!=2 || $1!="schema" || $2!="shipyard-equivalence-inputs/v1")bad=1;next}
  if(inputs_done){bad=1;next}
  if($1=="end"){if(NF!=2 || !count($2) || $2+0!=expected_count)bad=1;inputs_done=1;next}
  if(NF!=4 || $1!="pair" || $2!~/^[a-z][a-z0-9-]*$/ || expected[$2]++ || !field($3) || !field($4))bad=1
  expected_count++;next
 }
 FNR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-equivalence-observations/v1")bad=1;next}
 {
  if(done){bad=1;next}
  if($1=="end"){if(NF!=2 || !count($2) || $2+0!=records)bad=1;done=1;next}
  records++
  if($1=="identity") {
   if(NF!=3 || observed || summarized || identities[$2]++)bad=1
   if($2=="execution-authority"){if($3!="none")bad=1}
   else if($2=="input-frame-sha256"){if($3!=digest)bad=1}
   else bad=1
  } else if($1=="observation") {
   if(NF!=5 || summarized || !($2 in expected) || seen[$2]++ || !count($4) || !count($5) || $5+0>$4+0 || $3!=($4+0==$5+0 ? "pass" : "fail"))bad=1
   observed++;differences+=$4;excused+=$5
  } else if($1=="summary") {
   if(NF!=6 || summarized++ || !count($3) || !count($4) || !count($5) || !count($6) || $3+0!=observed || $4+0!=differences || $5+0!=excused || $2!=($4+0==$5+0 && $6+0==0 ? "pass" : "fail") || status!=($2=="pass" ? 0 : 1))bad=1
  } else bad=1
 }
 END {
  for(id in expected)if(seen[id]!=1)bad=1
  exit (bad || !inputs_done || !expected_count || !done || summarized!=1 || observed!=expected_count || identities["execution-authority"]!=1 || identities["input-frame-sha256"]!=1) ? 2 : 0
 }
' "$w/pairs" "$w/observations" || exit 2
cmp -s "$pairs" "$w/pairs" && cmp -s "$observations" "$w/observations" || exit 2
exit "$status"
