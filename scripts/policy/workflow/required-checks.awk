# platform: host-agnostic
# spec: tests/required-checks.bats -- discover declared check names from the single native model; names alone are not execution proof.
BEGIN {FS="\t"}
function decode(s) {gsub(/%09/,"\t",s);gsub(/%0A/,"\n",s);gsub(/%0D/,"\r",s);gsub(/%25/,"%",s);return s}
function unpointer(s) {gsub(/~1/,"/",s);gsub(/~0/,"~",s);return s}
function fail(message) {print "required-checks: " source ": " message > "/dev/stderr";bad=1}
function conventions(s) {return s=="./.github/workflows/family-conventions.yml" || s~/^Mavergreen\/shipyard\/\.github\/workflows\/family-conventions[.]yml@[A-Za-z0-9_.\/-]+$/}
function settled(s) {return s~/^Mavergreen\/shipyard\/\.github\/workflows\/ingredients-settled[.]yml@[A-Za-z0-9_.\/-]+$/}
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
  else print want
 }
 exit bad?1:0
}
