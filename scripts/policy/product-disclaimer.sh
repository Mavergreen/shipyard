#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-product-disclaimer-test.sh -- recognize the supported standalone README disclaimer form.
set -eu
LC_ALL=C;export LC_ALL
[ "$#" = 1 ] && [ -f "$1" ] && [ ! -L "$1" ] || {
 printf '%s\n' 'usage: product-disclaimer.sh README.md' >&2;exit 2;
}
status=0
awk '
 function paragraph_done(plain) {
  plain=tolower(paragraph)
  if(plain~/^\*\*.*\*\*$/)plain=substr(plain,3,length(plain)-4)
  if(plain~/^(an )?unofficial community build[.,;] +not affiliated with [a-z0-9][^<>\140]*[.!]$/)found=1
  paragraph="";invalid=0
 }
 {
  sub(/\r$/,"")
  if(comment) {if(index($0,"-->"))comment=0;next}
  if(fence!="") {
   line=$0;sub(/^ ? ? ?/,"",line)
   if($0!~/^(    |\t)/ && line~("^" fence substr(fence,1,1) "*[[:space:]]*$"))fence=""
   next
  }
  if(raw!="") {if(tolower($0)~("</" raw ">"))raw="";next}
  line=$0;sub(/^ ? ? ?/,"",line)
  if($0!~/^(    |\t)/ && match(line,/^(```+|~~~+)/)) {
   paragraph_done();fence=substr(line,1,RLENGTH);next
  }
  if(index($0,"<!--")) {
   paragraph_done()
   comment=(index($0,"-->")==0);next
  }
  if(match(tolower(line),/^<(pre|script|style|textarea|div|section|article|template|blockquote)([[:space:]>\/])/)) {
   paragraph_done();raw=substr(tolower(line),2,RLENGTH-2)
   if(tolower(line)~("</" raw ">"))raw=""
   next
  }
  if($0~/^[[:space:]]*$/ || line~/^#+[[:space:]]/) {paragraph_done();next}
  if($0~/^(    |\t)/ || line~/^(>|<|- |\* |[0-9]+[.)] )/)invalid=1
  if(invalid) {paragraph="";next}
  sub(/[[:space:]]+$/,"",line)
  paragraph=(paragraph==""?line:paragraph " " line)
 }
 END{paragraph_done();exit found?0:3}
' < "$1" || status=$?
case "$status" in 0)exit 0;;3);;*)exit 2;;esac
printf '%s\n' 'product-disclaimer: add a standalone unofficial community build and non-affiliation statement' >&2
exit 1
