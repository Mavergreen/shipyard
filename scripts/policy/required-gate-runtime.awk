# platform: host-agnostic
# spec: tests/required-gate-native-test.sh -- the runtime gate and trusted producer adapter share one finite result predicate.
BEGIN {FS="\t"}
 function invalid(message) {print "::error::required-gate: " message;exit 2}
 $1~/^(map|list|scalar)$/ {
  path=$2;kind[path]=$1;type[path]=$3;value[path]=$4
  n=split(path,parts,"/")
  if(n==2) {jobs[count++]=parts[2];if(parts[2]!~/^[A-Za-z_][A-Za-z_0-9-]*$/ || $1!="map")bad_job=1}
 }
 END {
  if(kind["$"]!="map")invalid("NEEDS_JSON must be a JSON object keyed by job")
  if(!count)invalid("the gate needs nothing -- wire every other job into needs:")
  if(bad_job)invalid("every dependency must have a valid job identity and an object value")
  for(i=0;i<count;i++) {
   job=jobs[i];path="$/" job "/result";present=(path in kind)
   if(required_gate_passes(kind[path],type[path],value[path]))continue
   result=(!present || type[path]=="null"?"no result":(kind[path]=="scalar"?value[path]:"invalid result"))
   print "::error::" job " " result;failed=1
  }
  exit failed?1:0
 }
