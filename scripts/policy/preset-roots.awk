# platform: host-agnostic
# spec: tests/policy-preset-roots-test.sh -- bind the installed hidden presets to the caller's root and per-checkout name.
BEGIN{FS="\t"}
$1~/^(map|list|scalar)$/ {
 kind[$2]=$1
 if($1=="scalar") {type[$2]=$3;value[$2]=$4}
 if($2~/^[$]\/configurePresets\/[0-9]+\/name$/ && $3=="string") {
  path=$2;sub(/\/name$/,"",path)
  name_count[$4]++;presets[$4]=path
 }
}
function check(name,arch, path,binary,root) {
 path=presets[name]
 binary=path "/binaryDir"
 root=path "/cacheVariables/MAVERICKS_PRESET_BUILD_ROOT"
 if(kind["$/configurePresets"]!="list" || name_count[name]!=1 || kind[path]!="map") {
  print name "\tfail\tshared hidden preset is missing or appears more than once"
  return
 }
 if((path "/inherits") in kind || "$/include" in kind) {
  print name "\tblocked\tadditional preset sources need explicit inheritance validation"
  return
 }
 if(type[path "/hidden"]!="boolean" || value[path "/hidden"]!="true" ||
    type[binary]!="string" || value[binary]!="$env{MAVERICKS_BUILD_ROOT}/${sourceDirName}-" arch ||
    type[root]!="string" || value[root]!="$env{MAVERICKS_BUILD_ROOT}" ||
    (path "/environment/MAVERICKS_BUILD_ROOT") in kind) {
  print name "\tfail\tshared preset does not derive its directory and guard root from the caller and checkout"
  return
 }
 print name "\tpass\tshared hidden preset derives its build directory and guard root from the caller"
}
END {
 check("mavericks-x86_64","x86_64")
 check("macos-arm64","arm64")
}
