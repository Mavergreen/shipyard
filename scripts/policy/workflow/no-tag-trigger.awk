# platform: host-agnostic
# spec: tests/policy-no-tag-trigger-test.sh -- inspect the typed event tree, never YAML comments, run strings or unrelated nested keys.
BEGIN {FS="\t"}
$1~/^(map|list|scalar)$/ {kind[$2]=$1;type[$2]=$3;value[$2]=$4;parent=$2;sub(/\/[^\/]*$/,"",parent);if($2!="$")children[parent]++}
function done(status,message) {print message;exit status}
function event_name(path) {return kind[path]=="scalar" && type[path]=="string" && value[path]!=""}
END {
 on="$/on";push=on "/push"
 if((push "/tags") in kind || (push "/tags-ignore") in kind)done(1,"push tag filters are retired, without exceptions")
 if(explicit_tags_only)done(0,"no explicit push tag filters")
 if(kind[on]=="scalar") {
  if(!event_name(on))done(2,"event scalar is not a nonempty string")
  if(value[on]=="push")done(1,"unfiltered push admits tag events")
  done(0,"no push event")
 }
 if(kind[on]=="list") {
  if(!children[on])done(2,"empty event list")
  for(i=0;i<children[on];i++) {p=on "/" i;if(!event_name(p))done(2,"event list contains a non-string");if(value[p]=="push")found=1}
  if(found)done(1,"unfiltered push admits tag events")
  done(0,"no push event")
 }
 if(kind[on]!="map" || !children[on])done(2,"missing or invalid event mapping")
 if(!(push in kind))done(0,"no push event")
 if(kind[push]=="scalar" && type[push]=="null")done(1,"unfiltered push admits tag events")
 if(kind[push]!="map")done(2,"push trigger must be a filter mapping or null")
 if((push "/branches") in kind && (push "/branches-ignore") in kind)done(2,"mutually exclusive branch filters")
 branch=""
 for(i in kind)if(index(i,push "/")==1 && substr(i,length(push)+2)!~/\//) {
  key=substr(i,length(push)+2)
  if(key!~/^(branches|branches-ignore|paths|paths-ignore)$/)done(2,"unsupported push filter")
  if(kind[i]!="list" || !children[i])done(2,"push filter must be a nonempty list")
  for(j=0;j<children[i];j++)if(!event_name(i "/" j))done(2,"push filter must contain nonempty strings")
  if(key~/^branches/)branch=i
 }
 if(branch=="")done(1,"push without branch filters admits tag events")
 done(0,"branch-filtered push excludes tag events; no explicit tag filters")
}
