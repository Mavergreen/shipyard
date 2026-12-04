# platform: host-agnostic
# spec: tests/policy-repackage-caller-test.sh -- read caller and dispatch input roles from complete typed workflow source.
BEGIN{FS="\t"}
function reject(message) {print message > "/dev/stderr";exit 1}
$1~/^(map|list|scalar)$/ {
 path=decode($2);kind[path]=$1;type[path]=$3;value[path]=decode($4)
 if(path~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/uses$/ && type[path]=="string" &&
    tolower(value[path])~/^mavergreen\/shipyard\/[.]github\/workflows\/repackage-on-ingredient-bump[.]yml@[^[:space:]@]+$/) {
  sub(/\/uses$/,"",path);caller=path;callers++
 }
 if(path~/^[$]\/on\/[^\/]+$/)events++
}
END {
 if(inspect=="release") {
  field="$/on/workflow_dispatch/inputs/" input
  if(type[field "/type"]!="string" || value[field "/type"]!="boolean")
   reject("dispatch target needs a declared boolean " input " input")
  exit 0
 }
 if(callers>1)reject("more than one reusable repackage job can consume the same trigger")
 if(inspect=="discover") {if(callers)print caller;exit 0}
 if(callers!=1)reject("the selected caller needs one shared reusable repackage job")
 trigger="$/on/push"
 if(kind["$/on"]!="map" || events!=1 || kind[trigger]!="map" ||
    kind[trigger "/branches"]!="list" || value[trigger "/branches/0"]!="main" ||
    (trigger "/branches/1") in kind || kind[trigger "/paths"]!="list")
  reject("repackage must trigger only for selected main branch push paths")
 for(path in kind)if(index(path,trigger "/")==1 && path!~/^[$]\/on\/push\/(branches|paths)(\/[0-9]+)?$/)
  reject("the repackage trigger contains an unsupported or additional push filter")
 permission=caller "/permissions"
 if(!(permission in kind))permission="$/permissions"
 if(kind[permission]!="map" || value[permission "/actions"]!="write")
  reject("the repackage call must grant actions write to dispatch the release")
 for(path in kind)if(index(path,permission "/")==1 && path!=permission "/actions" && value[path]!~/^(read|none)$/)
  reject("the caller grants write authority outside release dispatch")
 release=caller "/with/dispatch-workflow";input=caller "/with/dispatch-field"
 file=release in kind?value[release]:"release.yml"
 field=input in kind?value[input]:"local_release=true"
 if(file!~/^[A-Za-z0-9_-][A-Za-z0-9_.-]*[.]ya?ml$/ || field!~/^[A-Za-z_][A-Za-z0-9_-]*=true$/)
  reject("the caller must identify one release workflow and boolean dispatch input")
 sub(/=true$/,"",field)
 print file "\t" field
}
