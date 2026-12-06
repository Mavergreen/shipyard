# platform: host-agnostic
# spec: tests/policy-renovate-manager-test.sh -- inspect typed manager declarations and the named extraction fields they supply.
BEGIN {FS="\t"}
function fail(path, reason) {
 print path ": " reason
 exit 1
}
function nonempty(path) {
 return kind[path]=="scalar" && type[path]=="string" && text[path]~/[^ \t\r\n]/
}
function string_list(path, selectors, child, count, value) {
 if(kind[path]!="list") return 0
 count=0
 while((child=path "/" count) in kind) {
  if(!nonempty(child)) return 0
  if(selectors) {
   value=text[child]
   gsub(/%09|%0A|%0D/," ",value)
   if(value!~/[^ ]/) return 0
  }
  count++
 }
 return count
}
function captures(pattern, group, needle, i, c, bracket) {
 needle="(?<" group ">"
 bracket=0
 for(i=1;i<=length(pattern);i++) {
  c=substr(pattern,i,1)
  if(c=="\\") {i++;continue}
  if(c=="[") bracket=1
  if(c=="]") bracket=0
  if(!bracket && c=="(" && substr(pattern,i,length(needle))==needle) return 1
 }
 return 0
}
function manager(path, patterns, matches, i, source, pattern, regex, selector, commit, digest, ref, tag, association) {
 if(kind[path]!="map") {
  if(!file_selectors_only)fail(path,"custom manager must be an object")
  return
 }
 if((path "/fileMatch") in kind) fail(path,"deprecated fileMatch; use managerFilePatterns")
 patterns=string_list(path "/managerFilePatterns",1)
 if(!patterns) fail(path,"custom manager needs nonempty managerFilePatterns")
 if(file_selectors_only)return
 matches=string_list(path "/matchStrings")
 if(!matches) fail(path,"custom manager needs nonempty matchStrings")
 selector=text[path "/customType"]
 if(!nonempty(path "/customType") || (selector!="regex" && selector!="jsonata")) fail(path,"unsupported customType")
 source=path "/datasourceTemplate"
 if((source in kind) && !nonempty(source)) fail(path,"datasourceTemplate must name a datasource")
 source=text[source]
 for(i=0;i<patterns;i++) {
  pattern=text[path "/managerFilePatterns/" i]
  if(pattern=="/^UPSTREAM_COMMIT$/" || pattern=="UPSTREAM_COMMIT") commit=1
 }
 if(commit && source!="git-refs") fail(path,"UPSTREAM_COMMIT requires git-refs")
 tag=path "/extractVersionTemplate"
 if((tag in kind) && !nonempty(tag)) fail(path,"extractVersionTemplate must be a nonempty string")
 if((tag in kind) && selector=="regex" && source~/^(github-tags|git-tags|gitea-tags)$/ &&
    text[tag]!~/[{][{]/ && !captures(text[tag],"version")) fail(path,"tag extraction needs a named version capture")
 if(selector!="regex" || source!="git-refs") return
 ref=nonempty(path "/currentValueTemplate")
 digest=0;association=0
 for(i=0;i<matches;i++) {
  regex=text[path "/matchStrings/" i]
  if(captures(regex,"currentDigest")) {
   digest=1
   if(ref || captures(regex,"currentValue")) association=1
  }
 }
 if((commit || ref) && !digest) fail(path,"git-refs needs a currentDigest capture for the pinned commit")
 if(digest && !association) fail(path,"git-refs currentDigest requires an associated ref")
}
$1~/^(map|list|scalar)$/ {kind[$2]=$1;type[$2]=$3;text[$2]=$4}
END {
 if(kind["$"]!="map") {
  if(file_selectors_only)exit
  fail("$","Renovate config must be an object")
 }
 declared=0
 for(j=0;j<2;j++) {
  root=j ? "$/regexManagers" : "$/customManagers"
  if(!(root in kind)) continue
  if(kind[root]!="list") {
   if(file_selectors_only)continue
   fail(root,"custom managers must be a list")
  }
  for(i=0;(root "/" i) in kind;i++) {
   manager(root "/" i)
   declared++
  }
 }
 if(file_selectors_only)exit
 if(declared) print "current managerFilePatterns and declared tag/ref extraction are consistent"
 else exit 3
}
