# platform: host-agnostic
# spec: tests/policy-line-bootstrap-cap-test.sh -- select the root Go dependency and its unambiguous local Renovate bounds.
BEGIN {FS="\t"}
$1~/^(map|list|scalar)$/ {shape[$2]=$1;type[$2]=$3;value[$2]=$4}
function root_go_manager(path, i,selector) {
 if(value[path "/datasourceTemplate"]!="golang-version" || value[path "/packageNameTemplate"]!="go" ||
    value[path "/depNameTemplate"]!~/^go-[0-9]+$/ || shape[path "/managerFilePatterns"]!="list")return ""
 for(i=0;(path "/managerFilePatterns/" i) in shape;i++) {
  selector=value[path "/managerFilePatterns/" i]
  if(type[path "/managerFilePatterns/" i]=="string" && selector~/^(UPSTREAM_VERSION|\/\^UPSTREAM_VERSION\$\/)$/)
   return value[path "/depNameTemplate"]
 }
 return ""
}
# spec: tests/policy-line-discovery-test.sh -- recognize the actual retired notification-only Go release selector from 21aeb789.
function notification_manager(path, i,selector) {
 if(value[path "/datasourceTemplate"]!="golang-version" || value[path "/packageNameTemplate"]!="go")return 0
 if(value[path "/depNameTemplate"]=="go-latest")return 1
 for(i=0;(path "/managerFilePatterns/" i) in shape;i++) {
  selector=value[path "/managerFilePatterns/" i]
  if(selector=="/^NEXT-LINE-WATCH$/" || selector=="NEXT-LINE-WATCH")return 1
 }
 for(i=0;(path "/matchStrings/" i) in shape;i++)
  if(value[path "/matchStrings/" i]~/^\^?LATEST_GO=[(][?]<currentValue>/)return 1
 return 0
}
function exact_cap(dependency, rules, i,path,j,selector,found,matches,opaque,key) {
 for(i=0;(path=rules "/" i) in shape;i++) {
  if(!((path "/allowedVersions") in shape))continue
  matches=opaque=0
  j=0
  while((path "/matchDepNames/" j) in shape) {
   key=path "/matchDepNames/" j
   selector=value[key]
   if(type[key]!="string" || selector!~/^[A-Za-z0-9_.-]+$/)opaque=1
   if(selector==dependency)matches=1
   j++
  }
  if(matches) {
   for(key in shape)if(index(key,path "/match")==1 &&
      substr(key,length(path)+1)!~/^\/matchDepNames(\/[0-9]+)?$/)opaque=1
   if((path "/extends") in shape)opaque=1
   if((path "/enabled") in shape && (type[path "/enabled"]!="boolean" || value[path "/enabled"]!="true"))opaque=1
  }
  if(!j || opaque)return "blocked"
  if(!matches)continue
  if(found++ || type[path "/allowedVersions"]!="string")return "blocked"
  cap=value[path "/allowedVersions"]
 }
 return (found && cap==bound)?"pass":"fail"
}
END {
 if(shape["$"]!="map") {
  # A valid non-object root cannot declare a Go manager. A known Go repository still needs its configuration.
  if(("$" in shape) && !go_repository && (inspect=="notification" || inspect=="identify"))exit 0
  exit 2
 }
 if(inspect=="notification") {
  for(branch=0;branch<2;branch++) {
   base=branch?"$/regexManagers":"$/customManagers"
   if(base in shape && shape[base]!="list")exit 2
   for(i=0;(base "/" i) in shape;i++)if(notification_manager(base "/" i))print base "/" i
  }
  exit
 }
 if(inspect=="identify") {
  path="$/customManagers"
  for(i=0;(path "/" i) in shape;i++) {
   selected=root_go_manager(path "/" i)
   if(selected!="") {if(n++)exit 2;manager=selected}
  }
  if(n)print manager
  exit
 }
 if(inspect!="caps" || dependency!~/^go-[0-9]+$/ || bound!~/^<[0-9]+[.][0-9]+$/)exit 2
 if(shape["$/packageRules"]!="list" && ("$/packageRules" in shape))exit 2
 print exact_cap(dependency,"$/packageRules") "\t" exact_cap("go","$/packageRules")
}
