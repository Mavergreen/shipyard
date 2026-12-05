# platform: host-agnostic
# spec: tests/policy-workflow-test-discovery-test.sh -- consider only complete runnable commands, excluding selective or tolerated checks.
BEGIN {
 FS="\t"
 if(locations!="") {
  while((read_location=(getline < locations))>0) {
   key=$1 "/" $2
   bound_checkout[key]=$3
   bound_script[key]=$4
  }
  close(locations)
  if(read_location<0)exit 2
 }
 if(presets!="") {
  while((read_preset=(getline preset_name < presets))>0)full_preset[preset_name]=1
  close(presets)
  if(read_preset<0)exit 2
 }
}
function required(path, guard,tolerate) {
 guard=value[path "/if"]
 tolerate=value[path "/continue-on-error"]
 return (guard=="" || guard=="true" || guard=="${{ true }}" ||
         guard=="success()" || guard=="${{ success() }}") &&
        (tolerate=="" || tolerate=="false" || tolerate=="${{ false }}")
}
function available(job, dependency, i, name) {
 if(readiness[job]=="visiting")return 0
 if(readiness[job]!="")return readiness[job]=="available"
 readiness[job]="visiting"
 if(kind[job]!="map" || !required(job)){readiness[job]="unavailable";return 0}
 dependency=job "/needs"
 if(!(dependency in kind)){readiness[job]="available";return 1}
 if(kind[dependency]=="scalar" && type[dependency]=="string") {
  if(!available("$/jobs/" value[dependency])){readiness[job]="unavailable";return 0}
 } else if(kind[dependency]=="list") {
  for(i=0;(dependency "/" i) in kind;i++) {
   name=value[dependency "/" i]
   if(type[dependency "/" i]!="string" || !available("$/jobs/" name)){readiness[job]="unavailable";return 0}
  }
 } else {readiness[job]="unavailable";return 0}
 readiness[job]="available"
 return 1
}
function setting(job,step,key) {
 if((step "/" key) in value)return value[step "/" key]
 if((job "/defaults/run/" key) in value)return value[job "/defaults/run/" key]
 return value["$/defaults/run/" key]
}
function discovery(body, parts, size, i, line, command, strict, origin) {
 ctest_preset=""
 gsub(/%0A/,"\n",body);size=split(body,parts,"\n")
 for(i=1;i<=size;i++) {
  line=parts[i];sub(/^[[:blank:]]+/,"",line);sub(/[[:blank:]]+$/,"",line)
  if(line=="" || line~/^#/ || (command=="" && line=="set -eu"))continue
  if(command!="")return ""
  command=line
 }
 if(command~/^ctest --(preset|test-dir) [A-Za-z0-9_.\/-]+( --output-on-failure)?$/) {
  if(command~/^ctest --preset /) {ctest_preset=command;sub(/^ctest --preset /,"",ctest_preset);sub(/ .*/,"",ctest_preset)}
  return "CTest driver, configured suite discovery"
 }
 if(!sub(/^(\/bin\/)?sh[[:blank:]]+/,"",command))return ""
 strict=sub(/[[:blank:]]+--strict-host$/,"",command)
 if(command~/^"[$](SHIPYARD_SCRIPTS|[{]SHIPYARD_SCRIPTS[}])\/run-repo-tests[.]sh"$/)origin="installed shared runner"
 else if(command~/^([.]\/)?scripts\/run-repo-tests[.]sh$/)origin="checkout-local shared runner"
 else return ""
 return origin (strict ? ", strict host discovery" : ", shell discovery")
}
$1~/^(map|list|scalar)$/ {
 kind[$2]=$1;type[$2]=$3;value[$2]=$4
 if($1=="scalar" && $3=="string" && $2~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/uses$/)calls[++call_count]=$2
 if($1=="scalar" && $3=="string" && $2~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/steps\/[0-9]+\/run$/)runs[++count]=$2
}
END {
 if(graph) {
  if(kind["$/on/workflow_call"]=="map" || type["$/on/workflow_call"]=="null" || value["$/on"]=="workflow_call")
   print "callable"
  else if(kind["$/on"]=="list")for(i=0;("$/on/" i) in value;i++)if(value["$/on/" i]=="workflow_call"){print "callable";break}
  for(i=1;i<=call_count;i++) {
   job=calls[i];sub(/\/uses$/,"",job)
   if(!required(job))continue
   if(!available(job))print "uncertain\treusable workflow prerequisites could not be verified"
   else if(value[calls[i]]~/^[.]\/[.]github\/workflows\/[A-Za-z0-9_.-]+[.]ya?ml$/)
    print "call\t" substr(value[calls[i]],3)
   else print "uncertain\tworkflow calls an unverified reusable workflow"
  }
 }
 for(i=1;i<=count;i++) {
  step=runs[i];sub(/\/run$/,"",step)
  job=step;sub(/\/steps\/[0-9]+$/,"",job)
  if(!((job "/runs-on") in value) || !required(job) || !required(step))continue
  cwd=setting(job,step,"working-directory")
  if(cwd!="" && cwd!="." && cwd!="./" && cwd!="${{ github.workspace }}")continue
  shell=setting(job,step,"shell")
  if(shell!="" && shell!="sh" && shell!="bash")continue
  route=discovery(value[runs[i]])
  if(route=="") {
   if(graph && test_kind=="shell" && value[runs[i]]~/^(sh|\/bin\/sh) [A-Za-z.][^%]*run-repo-tests[.]sh/)
    print "uncertain\tshared runner may be routed through a shell wrapper"
   continue
  }
  subject=step;sub(/^[$]\/jobs\//,"",subject);sub(/\/steps\//,"/",subject)
  if(graph) {
   route_kind=(route~/^CTest/? "ctest":"shell")
   if(route_kind!=test_kind)continue
   if(!available(job) || bound_checkout[subject]!=1 ||
      (route~/^installed/ && bound_script[subject]!="installed") ||
      (route~/^checkout-local/ && native_runner!=1))
    print "uncertain\twhole-suite command lacks a bound checkout or authoritative runner"
   else if(ctest_preset!="" && !full_preset[ctest_preset])
    print "uncertain\tCTest preset membership or filters could not be verified"
   else print "route\t" subject "\t" route_kind
  }
  else print "result\tworkflow-test-discovery\tpass\t" subject "\t" route "\t-"
 }
}
