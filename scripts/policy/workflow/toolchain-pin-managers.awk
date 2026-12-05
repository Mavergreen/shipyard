# platform: host-agnostic
# spec: tests/policy-toolchain-pins-test.sh -- read an exact github-releases manager for the tracked pin and forbid a local Recaulk duplicate.
BEGIN {FS="\t"}
function config_decode(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function selects_pin(pattern,body) {
 if(pattern==pin)return 1
 if(pattern~/^\/\^.*[$]\/$/) {
  body=substr(pattern,3,length(pattern)-4)
  gsub(/\\[.]/,"",body)
  if(body~/^[A-Za-z0-9_\/-]+$/)return 0
  return -1
 }
 return pattern~/^[A-Za-z0-9_.\/-]+$/?0:-1
}
function known_manager(path, repo,expression) {
 repo=value[path "/packageNameTemplate"]
 if(repo=="")repo=value[path "/depNameTemplate"]
 expression=value[path "/matchStrings/0"]
 return value[path "/customType"]=="regex" && value[path "/datasourceTemplate"]=="github-releases" &&
  tolower(repo)==tolower(repository) && !(path "/matchStrings/1" in kind) &&
  (expression=="^(?<currentValue>\\S+)\\s*$" || expression=="^(?<currentValue>[^\\s]+)\\s*$" ||
   expression=="(?<currentValue>[^\\s]+)" || expression=="^(?<currentValue>.+?)\\s*$") &&
  !(path "/currentValueTemplate" in kind) && !(path "/matchStringsStrategy" in kind)
}
function may_disable(path, node,filter,matched,seen) {
 for(node in kind)if(index(node,path "/match")==1) {
  filter=substr(node,length(path)+1)
  if(filter!~/^\/(matchDepNames|matchPackageNames)(\/[0-9]+)?$/)return 1
  if(kind[node]!="scalar")continue
  seen=1
  if(value[node]!~/^[A-Za-z0-9_.\/-]+$/ || tolower(value[node])==tolower(repository) ||
     (pin=="components/recaulk/version" && tolower(value[node])=="recaulk"))matched=1
 }
 return !seen || matched
}
$1~/^(map|list|scalar)$/ {node=config_decode($2);kind[node]=$1;value[node]=config_decode($4)}
END {
 if(kind["$"]!="map")exit 2
 if("$/regexManagers" in kind)exit 2
 if(value["$/enabled"]=="false")exit 1
 for(i=0;((path="$/packageRules/" i) in kind);i++)
  if(value[path "/enabled"]=="false" && may_disable(path))exit 2
 if("$/enabledManagers" in kind) {
  for(node in kind)if(node~/^[$]\/enabledManagers\/[0-9]+$/ && value[node]=="custom.regex")enabled=1
  if(!enabled)exit 1
 }
 if("$/customManagers" in kind && kind["$/customManagers"]!="list")exit 2
 for(i=0;((path="$/customManagers/" i) in kind);i++) {
  if(path "/fileMatch" in kind)opaque=1
  matches=0
  for(j=0;((key=path "/managerFilePatterns/" j) in kind);j++) {
   pattern=value[key]
   verdict=(pattern=="/^" pin "$/")?1:selects_pin(pattern)
   if(verdict<0)opaque=1
   if(verdict>0)matches=1
  }
  if(!j)opaque=1
  if(matches) {
   found++
   if(known_manager(path))valid++
  }
 }
 if(inherited) {
  if(found)exit 1
  if(opaque)exit 2
  if(value["$/extends/0"]!="github>Mavergreen/shipyard" || "$/extends/1" in kind)exit 1
  exit 0
 }
 if(opaque)exit 2
 exit !(found==1 && valid==1)
}
