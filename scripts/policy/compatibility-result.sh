#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-compatibility-result-test.sh -- validate every native strict batch observation and captured status; recorded paths are data, not fresh inputs or execution authority.
set -eu
[ $# = 4 ] || exit 2
frame=$1;facts=$2;observations=$3;status=$4
case "$status" in 0|1);;*)exit 2;;esac
for input in "$frame" "$facts" "$observations";do [ -f "$input" ] && [ ! -L "$input" ] && [ -r "$input" ] || exit 2;done
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-result.XXXXXX")
trap 'rc=$?;rm -rf "$w";exit "$rc"' EXIT
cp "$frame" "$w/frame";cp "$facts" "$w/facts";cp "$observations" "$w/observations"
for input in frame facts observations;do
 LC_ALL=C tr -d '\000' < "$w/$input" > "$w/filtered" || exit 2
 cmp -s "$w/$input" "$w/filtered" || exit 2
done
sha() { shasum -a 256 < "$1" > "$w/hash" || exit 2;read -r digest rest < "$w/hash" || exit 2;printf '%s\n' "$digest"; }
frame_digest=$(sha "$w/frame");facts_digest=$(sha "$w/facts")
: > "$w/artifacts";: > "$w/contexts"
LC_ALL=C awk -F '\t' -v artifacts="$w/artifacts" -v contexts="$w/contexts" -f "$SELF/../lib/compatibility-inputs.awk" "$w/frame" || exit 2
LC_ALL=C awk -F '\t' -v frame_digest="$frame_digest" -v facts_digest="$facts_digest" -v status="$status" '
 function number(s){return s~/^[0-9]+$/ && length(s)<=10 && s+0<=2147483647}
 FILENAME==ARGV[1] {expected[$2]=1;n++;next}
 FILENAME==ARGV[2] {split($0,fact,/ +/);type=fact[2];sub(/:.*/,"",type);declarations[++declared]=type;next}
 FNR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-compatibility-observations/v1")bad=1;next}
 {
  if(done){bad=1;next}
  if($1=="end"){if(NF!=2 || !number($2) || $2+0!=records)bad=1;done=1;next}
  records++
  if($1=="identity") {
   if(NF!=3 || observed || unused || summarized || identities[$2]++)bad=1
   if($2=="execution-authority"){if($3!="none")bad=1}
   else if($2=="input-frame-sha256"){if($3!=frame_digest)bad=1}
   else if($2=="declarations-sha256"){if($3!=facts_digest)bad=1}
   else if($2=="objc-mode"){if($3!="strict")bad=1}
   else bad=1
  } else if($1=="observation") {
   if(NF!=5 || unused || summarized || !($2 in expected) || seen[$2]++ || $3!~/^(pass|fail)$/ || !number($4) || $4+0>1 || !number($5) || $5+0>1)bad=1
   observed++;if($3=="fail")failed++
  } else if($1=="unused") {
   if(NF!=3 || summarized || $2!~/^(sdk-pin|objc-api)$/ || !number($3) || $3+0<1 || declarations[$3]!=$2 || unused_seen[$3]++)bad=1
   unused++
  } else if($1=="summary") {
   if(NF!=5 || summarized++ || !number($3) || !number($4) || !number($5) || $3+0!=observed || $4+0!=failed || $5+0!=unused || $2!=(failed+unused==0 ? "pass" : "fail") || status!=($2=="pass" ? 0 : 1))bad=1
  } else bad=1
 }
 END {
  for(id in expected)if(seen[id]!=1)bad=1
  if(identities["execution-authority"]!=1 || identities["input-frame-sha256"]!=1 || identities["declarations-sha256"]!=1 || identities["objc-mode"]!=1)bad=1
  exit (bad || !done || summarized!=1 || observed!=n) ? 2 : 0
 }
' "$w/artifacts" "$w/facts" "$w/observations" || exit 2
cmp -s "$frame" "$w/frame" && cmp -s "$facts" "$w/facts" && cmp -s "$observations" "$w/observations" || exit 2
exit "$status"
