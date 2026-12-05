# platform: host-agnostic
# spec: tests/policy-conventions-wired-test.sh -- bind the required shared gate job to authored workflow fields and checkout roots.
BEGIN {FS="\t"}
$1~/^(map|list|scalar)$/ {
 kind[$2]=$1; type[$2]=$3; value[$2]=$4
 if($2~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*$/)jobs[++count]=$2
}
function compact(s) {gsub(/[ \t]/,"",s);return s}
function mandatory(path, cond,soft) {
 cond=path "/if";soft=path "/continue-on-error"
 return (!(cond in kind) || (type[cond]=="string" && compact(value[cond])~/^(success\(\)|[$][{][{]success\(\)[}][}])$/)) &&
        (!(soft in kind) || (type[soft]=="boolean" && value[soft]=="false"))
}
function disabled(path, cond) {
 cond=path "/if"
 return (type[cond]=="boolean" && value[cond]=="false") ||
        (type[cond]=="string" && compact(value[cond])~/^(false|[$][{][{]false[}][}])$/)
}
function approved_reference(ref) {return ref ~ /^v1([.][0-9]+[.][0-9]+)?$/}
function eligible_job(job) {
 return mandatory(job) && !((job "/needs") in kind) && !((job "/strategy") in kind) && !((job "/concurrency") in kind)
}
function root_checkout(step, ref,repo,path,field) {
 ref=step "/with/ref";repo=step "/with/repository";path=step "/with/path"
 if(value[step "/uses"]!~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ || !mandatory(step) ||
    ((ref in kind) && compact(value[ref])!="${{github.sha}}") ||
    ((repo in kind) && compact(value[repo])!="${{github.repository}}") || ((path in kind) && value[path]!="."))return 0
 for(field in kind)if(index(field,step "/with/")==1 && field!~/\/(ref|repository|path|fetch-depth|persist-credentials|fetch-tags|token|submodules|lfs)$/)return 0
 return 1
}
function local_gate(job, shared, i,step,root_ready,shared_ready,run,destination) {
 if(!eligible_job(job) || value[job "/runs-on"]!~/^ubuntu-[a-z0-9.]+$/ ||
    ("$/defaults/run" in kind) || ((job "/defaults/run") in kind))return 0
 run=shared?"sh .shipyard/scripts/check-family-conventions.sh":"sh scripts/check-family-conventions.sh"
 for(i=0;((job "/steps/" i) in kind);i++) {
  step=job "/steps/" i
  if(value[step "/uses"]~/^actions\/checkout@/) {
   destination=value[step "/with/path"]
   if(destination=="" || destination==".")root_ready=root_checkout(step)
   if(shared && destination==".shipyard") {
    shared_ready=(value[step "/uses"]~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ &&
      tolower(value[step "/with/repository"])=="mavergreen/shipyard" &&
      compact(value[step "/with/ref"])=="${{inputs.shipyard-ref}}" && mandatory(step))
   }
  }
  if(type[step "/run"]=="string" && value[step "/run"]==run && mandatory(step) &&
     !((step "/working-directory") in kind) &&
     (!((step "/shell") in kind) || value[step "/shell"]~/^(bash|sh)$/) &&
     root_ready && (!shared || shared_ready))return 1
 }
 return 0
}
END {
 if(kind["$/jobs"]!="map" || !count)exit 2
 if(mode=="local-linux" || mode=="local-family") {
  if(mode=="local-family" && !approved_reference(value["$/on/workflow_call/inputs/shipyard-ref/default"]))exit 1
  if(!(kind["$/on/workflow_call"]=="map" || type["$/on/workflow_call"]=="null" ||
       (type["$/on"]=="string" && value["$/on"]=="workflow_call")))exit 1
  for(i=1;i<=count;i++)if(local_gate(jobs[i],mode=="local-family"))exit 0
  exit 1
 }
 for(i=1;i<=count;i++) {
  job=jobs[i];uses=value[job "/uses"]
  if(tolower(uses)~/^mavergreen\/shipyard\/\.github\/workflows\/family-conventions[.]yml@/) {
   declared=uses;sub(/^[^@]*@/,"",declared)
   if(!approved_reference(declared))continue
   role="remote"
  } else if(self && uses=="./.github/workflows/family-conventions.yml")role="local-family"
  else if(self && uses=="./.github/workflows/linux-host.yml")role="local-linux"
  else continue
  if(disabled(job))continue
  input=job "/with/shipyard-ref"
  if((input in kind) && (type[input]!="string" || !approved_reference(value[input])))continue
  for(field in kind)if(index(field,job "/with/")==1 && (field!=input || role=="local-linux"))unsupported=1
  if(unsupported || !eligible_job(job)) {print "unknown";unsupported=0;continue}
  print role
 }
}
