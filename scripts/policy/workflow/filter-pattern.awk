# platform: host-agnostic
# spec: tests/policy-workflow-applicable-test.sh and tests/ingredient-pins-test.sh -- one GitHub trigger glob language.
function pattern(s, i,c,out,part,j,last,k,a,b,alphabet) {
 if(s=="" || index(s,"${{") || s ~ /[\t\r\n]/)finish("cannot-verify","unsupported dynamic or empty filter")
 out="^";last=0
 for(i=1;i<=length(s);i++) {
  c=substr(s,i,1)
  if(c=="\\") {c=substr(s,++i,1);if(c=="")finish("cannot-verify","incomplete filter escape");if(c ~ /[.\[\]()*+?^$|\\{}]/)out=out "\\";out=out c;last=1}
  else if(c=="*") {
   if(substr(s,i+1,1)=="*") {i++;if(substr(s,i+1,1)=="/") {i++;out=out "(.*/)?"}else out=out ".*"}else out=out "[^\/]*"
   last=0
  } else if(c=="+" || c=="?") {if(!last)finish("cannot-verify","unsupported filter quantifier");out=out c;last=0}
  else if(c=="[") {
   j=index(substr(s,i+1),"]");if(!j)finish("cannot-verify","unclosed filter class")
   part=substr(s,i+1,j-1);if(part=="" || part !~ /^[A-Za-z0-9-]+$/ || part ~ /^-|-$|--/)finish("cannot-verify","unsupported filter class")
   alphabet="0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
   for(k=1;k<=length(part);k++) {
    a=substr(part,k,1);if(a !~ /^[A-Za-z0-9]$/)finish("cannot-verify","invalid filter class")
    if(substr(part,k+1,1)=="-") {
     b=substr(part,k+2,1)
     if(b=="" || index(alphabet,a)>index(alphabet,b) || !((a~/[a-z]/ && b~/[a-z]/) || (a~/[A-Z]/ && b~/[A-Z]/) || (a~/[0-9]/ && b~/[0-9]/)))finish("cannot-verify","invalid filter range")
     k+=2
    }
   }
   out=out "[" part "]";i+=j;last=1
  } else {if(c ~ /[.()^$|{}\]]/)out=out "\\";out=out c;last=1}
 }
 return out "$"
}
