# platform: host-agnostic
# spec: tests/policy-workflow-applicable-test.sh -- GitHub trigger filters, never workflow age or active state, determine applicability.
BEGIN {event=ENVIRON["SHIPYARD_QUERY_EVENT"];ref=ENVIRON["SHIPYARD_QUERY_REF"];base_ref=ENVIRON["SHIPYARD_QUERY_BASE"];default_ref=ENVIRON["SHIPYARD_QUERY_DEFAULT"];FS="\t";answer="cannot-verify";reason="missing context"}
function decode(s) {gsub(/%09/,"\t",s);gsub(/%0A/,"\n",s);gsub(/%0D/,"\r",s);gsub(/%25/,"%",s);return s}
function enc(s) {gsub(/%/,"%25",s);gsub(/\t/,"%09",s);gsub(/\n/,"%0A",s);gsub(/\r/,"%0D",s);return s}
function finish(value,message) {answer=value;reason=message;report();exit (value=="cannot-verify"?2:0)}
function report() {
 print "schema\tshipyard-workflow-applicability/v1"
 print "identity\tsource-sha256\t" source_sha
 print "identity\tsource-revision\t" source_rev
 print "identity\tevent\t" enc(event)
 print "identity\tref\t" enc(ref)
 print "identity\tbase-ref\t" enc(base_ref)
 print "identity\tdefault-ref\t" enc(default_ref)
 print "identity\tpaths-sha256\t" paths_sha
 print "applicable\t" answer "\t" enc(reason)
 print "end\t8"
}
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
function filters(path,value,ignore, i,p,negative,matched,positive,compiled) {
 if(!(path in kind))return 1
 if(kind[path]!="list" || !children[path])finish("cannot-verify","filter must be a nonempty list")
 matched=0;positive=0
 for(i=0;i<children[path];i++) {
  p=path "/" i;if(kind[p]!="scalar" || type[p]!="string")finish("cannot-verify","filter must contain strings")
  p=val[p];negative=(substr(p,1,1)=="!");if(negative)p=substr(p,2);else positive=1
  if(ignore && negative)finish("cannot-verify","negative ignore pattern is unsupported")
  compiled=pattern(p);if(value ~ compiled)matched=!negative
 }
 if(!positive)finish("cannot-verify","filter lacks positive pattern")
 return ignore?!matched:matched
}
function has(path) {return path in kind}
function known_filters(base, i,parts,n,key) {
 for(i in kind)if(index(i,base "/")==1) {
  n=split(substr(i,length(base)+2),parts,"/");key=parts[1]
  if(key!~/^(branches|branches-ignore|tags|tags-ignore|paths|paths-ignore|types)$/)finish("cannot-verify","unsupported trigger filter " key)
 }
 if(has(base "/branches") && has(base "/branches-ignore"))finish("cannot-verify","branches and branches-ignore are mutually exclusive")
 if(has(base "/tags") && has(base "/tags-ignore"))finish("cannot-verify","tags and tags-ignore are mutually exclusive")
 if(has(base "/paths") && has(base "/paths-ignore"))finish("cannot-verify","paths and paths-ignore are mutually exclusive")
 for(i=1;i<=6;i++) {
  key=(i==1?"branches":i==2?"branches-ignore":i==3?"tags":i==4?"tags-ignore":i==5?"paths":"paths-ignore")
  filters(base "/" key,"",key ~ /-ignore$/)
 }
}
FILENAME==model {
 if($1=="identity") {if($2=="source-sha256")source_sha=$3;if($2=="source-revision")source_rev=$3}
 if($1 ~ /^(map|list|scalar)$/) {
  p=decode($2);kind[p]=$1;if($1=="scalar") {type[p]=$3;val[p]=decode($4)}
  parent=p;sub(/\/[^\/]*$/,"",parent);if(p!="$")children[parent]++
 }
 next
}
{changed[++changed_count]=$0}
END {
 if(source_rev=="")source_rev="sha256:" source_sha
 if(event=="" || ref=="")finish("cannot-verify","event and ref are required")
 if(kind["$"]!="map" || !has("$/on"))finish("cannot-verify","workflow lacks on mapping or event")
 on="$/on";found=0;base=on "/" event
 if(kind[on]=="scalar") {if(type[on]!="string")finish("cannot-verify","event scalar is not a string");found=(val[on]==event)}
 else if(kind[on]=="list") {for(i=0;i<children[on];i++) {if(type[on "/" i]!="string")finish("cannot-verify","event list must contain strings");if(val[on "/" i]==event)found=1}}
 else if(kind[on]=="map")found=has(base)
 else finish("cannot-verify","invalid on structure")
 if(!found)finish("no","event is absent from current workflow")
 if(event=="schedule") {
  if(kind[base]!="list" || !children[base])finish("cannot-verify","schedule requires cron entries")
  for(i=0;i<children[base];i++)if(kind[base "/" i]!="map" || type[base "/" i "/cron"]!="string" || val[base "/" i "/cron"]=="")finish("cannot-verify","schedule requires cron strings")
 } else if(has(base) && kind[base]!="map" && !(kind[base]=="scalar" && type[base]=="null"))finish("cannot-verify","event options must be a mapping")
 if(event=="workflow_dispatch")finish("yes","dispatch event is declared; dispatch is not a push")
 if(event=="schedule" || event=="repository_dispatch") {
  if(default_ref=="")finish("cannot-verify","default branch context is required")
  if(ref!=default_ref)finish("no","event runs on default branch only")
  finish("yes","default branch event is declared")
 }
 if(event!~/^(push|pull_request|pull_request_target)$/)finish("cannot-verify","event-specific context is unsupported")
 if(has(base) && kind[base]!="map" && !(kind[base]=="scalar" && type[base]=="null"))finish("cannot-verify","event options must be a mapping")
 known_filters(base)
 if(has(base "/types"))finish("cannot-verify","activity type context is required")
 if(event!="push") {
  if(base_ref!~/^refs\/heads\//)finish("cannot-verify","pull request base ref is required")
  branch=substr(base_ref,12);category="branches"
  if(has(base "/tags") || has(base "/tags-ignore"))finish("cannot-verify","tag filters are not valid pull request filters")
 } else if(ref ~ /^refs\/heads\//) {branch=substr(ref,12);category="branches"}
 else if(ref ~ /^refs\/tags\//) {branch=substr(ref,11);category="tags"}
 else finish("cannot-verify","push requires a branch or tag ref")
 other=(category=="branches"?"tags":"branches")
 if(!has(base "/" category) && !has(base "/" category "-ignore") && (has(base "/" other) || has(base "/" other "-ignore")))finish("no","only the other ref category is configured")
 if(!filters(base "/" category,branch,0) || !filters(base "/" category "-ignore",branch,1))finish("no","ref is excluded by current filters")
 if(category!="tags" && (has(base "/paths") || has(base "/paths-ignore"))) {
  if(paths_sha=="-")finish("cannot-verify","changed paths context is required")
  accepted=0
  for(i=1;i<=changed_count;i++)if(filters(base "/paths",changed[i],0) && filters(base "/paths-ignore",changed[i],1))accepted=1
  if(!accepted)finish("no","no changed path is included")
 }
 finish("yes","current event, ref and path filters apply")
}
