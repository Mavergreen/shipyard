#!/bin/sh
# platform: host-agnostic
# spec: tests/artifact-conformance-test.sh -- compare a displayed floor to the shipped product package, with deliberate cross companions handled independently.
set -eu
[ "$#" = 2 ] && [ -f "$1" ] || exit 2
LC_ALL=C awk -v expected="$2" '
 function valid(s) {return s ~ /^[0-9]+[.][0-9]+([.][0-9]+)?$/}
 $1=="notes-floor" {
   if (++claims>1 || NF!=3 || $2!="RELEASE_NOTES.md" || !valid($3)) bad=1
   stated=$3
 }
 $1=="pkg" && $3==expected && $5~/^dev[.]mavergreen[.]/ {
   if ($2 in floor) bad_package=1
   floor[$2]=$4; identifier[$2]=$5; shipped[$5]=1; names[++count]=$2
 }
 END {
   if(!claims)exit 0
   if(bad || bad_package) {print "ambiguous or malformed release notes install-floor evidence";exit 1}
   for(i=1;i<=count;i++) {
     file=names[i]; id=identifier[file]
     if(id ~ /^dev[.]mavergreen[.](clang[.]clang[0-9]+|golang[.]go[0-9]+)-cross$/) {
       sub(/-cross$/, "", id)
       if(id in shipped)continue
     }
     measured++
     if(!valid(floor[file])) {print file " does not declare a measurable package install floor";failed=1}
     else if(stated!=floor[file]) {print "the release notes say " stated " but " file " declares " floor[file];failed=1}
   }
   if(!measured) {print "no owning product package provides an install floor for the notes";failed=1}
   exit failed?1:0
 }
' "$1"
