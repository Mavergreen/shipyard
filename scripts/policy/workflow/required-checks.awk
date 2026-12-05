# platform: host-agnostic
# spec: tests/required-checks.bats -- discover declared check names from the single native model; names alone are not execution proof.
BEGIN {FS="\t"}
function decode(s) {gsub(/%09/,"\t",s);gsub(/%0A/,"\n",s);gsub(/%0D/,"\r",s);gsub(/%25/,"%",s);return s}
function unpointer(s) {gsub(/~1/,"/",s);gsub(/~0/,"~",s);return s}
function fail(message) {print "required-checks: " source ": " message > "/dev/stderr";bad=1}
function conventions(s) {return s=="./.github/workflows/family-conventions.yml" || s~/^Mavergreen\/shipyard\/\.github\/workflows\/family-conventions[.]yml@[A-Za-z0-9_.\/-]+$/}
function settled(s) {return s~/^Mavergreen\/shipyard\/\.github\/workflows\/ingredients-settled[.]yml@[A-Za-z0-9_.\/-]+$/}
function compact(text) {
 gsub(/[[:space:]]+/,"",text)
 return tolower(text)
}
function condition(text) {
 text=compact(text)
 sub(/^[$][{][{]/,"",text)
 sub(/[}][}]$/,"",text)
 return text
}
function disabled(path) {
 return (path in kind) && !(kind[path]=="scalar" && type[path]=="boolean" && value[path]=="false")
}
function plain_step(step, cond) {
 cond=step "/if"
 return !disabled(step "/continue-on-error") &&
        (!(cond in kind) || (type[cond]=="string" && condition(value[cond])=="success()"))
}
function gate_needs(base, field,n,i,j,job,seen) {
 field=base "/needs"
 if(kind[field]=="scalar" && type[field]=="string") {
  seen[value[field]]=1;n=1
 } else if(kind[field]=="list") {
  for(j=0;(field "/" j) in kind;j++) {
   if(type[field "/" j]!="string" || seen[value[field "/" j]]++)return 0
   n++
  }
 } else return 0
 if(n!=count-1 || !n || seen["required"])return 0
 for(i=0;i<count;i++) {
  job=unpointer(jobs[i])
  if(job!="required" && !seen[job])return 0
 }
 return 1
}
function same_checkout(step, reference,repo,path) {
 if(!plain_step(step))return 0
 reference=step "/with/ref";repo=step "/with/repository";path=step "/with/path"
 return (!(reference in kind) || compact(value[reference])=="${{github.sha}}") &&
        (!(repo in kind) || compact(value[repo])=="${{github.repository}}") &&
        (!(path in kind) || value[path]==".")
}
function gate_check(base, i,step,uses,guard,action_count,local_ready,context) {
 guard=base "/if"
 if(type[guard]!="string" || condition(value[guard])!~/^(always\(\)|!cancelled\(\))$/)
  fail("the required job must run after failed dependencies")
 if(disabled(base "/continue-on-error") || (base "/strategy/matrix" in kind))
  fail("the required job must produce one failing check when a required dependency fails")
 if(!gate_needs(base))fail("the required job must need every other job exactly once")
 for(i=0;(base "/steps/" i) in kind;i++) {
  step=base "/steps/" i;uses=value[step "/uses"]
  if(uses=="./.github/actions/required-gate" || uses=="Mavergreen/shipyard/.github/actions/required-gate@v1") {
   action_count++
   if(!plain_step(step))fail("the gate action must run and fail normally")
   context=step "/with/needs"
   if(type[context]!="string" || compact(value[context])!="${{tojson(needs)}}")
    fail("the required-gate action must receive the current toJSON(needs) context")
   if(uses=="./.github/actions/required-gate") {
    if(!local_ready)fail("the local required-gate action must follow a required checkout of the current source")
    local_action=1
   }
  } else local_ready=(uses~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ && same_checkout(step))
 }
 if(action_count!=1)fail("the required job must use one registered shared required-gate action")
}
$1~/^(map|list|scalar)$/ {
 p=decode($2);kind[p]=$1;type[p]=$3;value[p]=decode($4)
 n=split(p,parts,"/");if(n==3 && parts[1]=="$" && parts[2]=="jobs") {jobs[count++]=parts[3];if($1!="map")fail("job must be a mapping")}
}
END {
 if(kind["$"]!="map")fail("not a workflow mapping")
 if(kind["$/jobs"]!="map" || !count)fail("workflow requires a nonempty jobs mapping")
 if(kind["$/on"]=="scalar" && (type["$/on"]!="string" || value["$/on"]==""))fail("on must declare an event string, list or mapping")
 if(kind["$/on"]!~/^(scalar|list|map)$/)fail("workflow requires an on declaration")
 if(kind["$/on"]=="map")pr=("$/on/pull_request" in kind)
 else if(kind["$/on"]=="scalar")pr=(type["$/on"]=="string" && value["$/on"]=="pull_request")
 else if(kind["$/on"]=="list")for(p in value)if(p~/^\$\/on\/[0-9]+$/ && type[p]=="string" && value[p]=="pull_request")pr=1
 all_conventions=(count>0);all_settled=(count>0)
 for(i=0;i<count;i++) {
  job=jobs[i];base="$/jobs/" job;uses=value[base "/uses"]
  name=((base "/name") in kind?value[base "/name"]:unpointer(job))
  if(name=="")name=unpointer(job)
  if(conventions(uses)) {
   if(name ~ /[\t\r\n]/ || index(name,"${{"))fail("check context name needs explicit dynamic-name evaluation")
   else print name " / conventions"
  } else all_conventions=0
  if(!settled(uses))all_settled=0
 }
 if(all_settled)print "ingredients-settled"
 else if(!all_conventions && pr) {
  want="required (" stem ")"
  if(kind["$/jobs/required"]!="map" || type["$/jobs/required/name"]!="string" || value["$/jobs/required/name"]!=want)fail("a pull_request workflow needs a job \"required\" named \"" want "\"")
  else {
   gate_check("$/jobs/required")
   if(!bad) {
    print want
    if(local_action)print "@local-required-gate"
   }
  }
 }
 exit bad?1:0
}
