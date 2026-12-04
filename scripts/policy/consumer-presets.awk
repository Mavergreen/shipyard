# platform: host-agnostic
# spec: tests/policy-consumer-presets-test.sh -- local inheritance cannot supply a second build-root authority.
function sources_supported( node,found) {
 if(kind["$/include"]!="list")return 0
 for(node in kind)if(node~/^[$]\/include\//) {
  if(node!~/^[$]\/include\/[0-9]+$/ ||
     type[node]!="string" ||
     value[node]!="/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/mavericks-presets.json")return 0
  found++
 }
 return found==1
}
function resolve(name,target,depth, path,parents,i) {
 if(depth>64 || active[name]) {unknown="cyclic or too-deep local preset inheritance";return}
 if(visited[name]++)return
 if(name=="mavericks-x86_64" || name=="macos-arm64") {
  if(name_count[name])violation="local preset shadows the installed Shipyard target"
  else if(name!=target)violation="inherits the Shipyard preset for the other architecture"
  else inherited=1
  return
 }
 path=presets[name]
 if(name_count[name]!=1 || kind[path]!="map") {unknown="unknown or duplicate local preset parent";return}
 if((path "/binaryDir") in kind || (path "/environment/MAVERICKS_BUILD_ROOT") in kind ||
    (path "/cacheVariables/MAVERICKS_BUILD_ROOT") in kind || (path "/cacheVariables/MAVERICKS_PRESET_BUILD_ROOT") in kind)
  violation="consumer or inherited local parent declares a build directory or root override"
 if(((path "/environment") in kind && kind[path "/environment"]!="map") ||
    ((path "/cacheVariables") in kind && kind[path "/cacheVariables"]!="map"))
  unknown="unavailable typed local environment or cache settings"
 parents=path "/inherits"
 active[name]=1
 if(parents in kind) {
  if(kind[parents]=="scalar" && type[parents]=="string")resolve(value[parents],target,depth+1)
  else if(kind[parents]=="list") {
   for(i=0;(parents "/" i) in kind;i++) {
    if(type[parents "/" i]!="string")unknown="unsupported local preset parent"
    else resolve(value[parents "/" i],target,depth+1)
   }
  } else unknown="unsupported local preset inheritance"
 }
 delete active[name]
}
function check_consumer(name,target, key) {
 if(!name_count[name])return
 reported++
 if(kind["$/configurePresets"]!="list" || !sources_supported()) {
  print name "\tblocked\tshared and local include ownership cannot be verified"
  return
 }
 for(key in visited)delete visited[key]
 inherited=0;unknown="";violation=""
 resolve(name,target,0)
 if(violation!="")print name "\tfail\t" violation
 else if(unknown!="")print name "\tblocked\t" unknown
 else if(!inherited)print name "\tfail\tconsumer does not inherit the matching installed target"
 else print name "\tpass\tconsumer inherits the matching shared target without a root override"
}
END {
 check_consumer("x86_64","mavericks-x86_64")
 check_consumer("arm64","macos-arm64")
 if(!reported)print ".\tnot-applicable\tno current architecture preset declarations"
}
