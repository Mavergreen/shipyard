# platform: host-agnostic
# spec: tests/policy-shared-publisher-only-test.sh -- named release publication jobs must reach the shared authority through tracked reusable edges.
$1=="entry" {entry[$2 SUBSEP $3]=1;next}
$1=="shared" {approved[$2 SUBSEP $3]=1;shared_workflow[$2]=1;next}
$1=="missing" {unavailable[$2 SUBSEP $3]=1;missing_workflow[$2]=1;next}
$1=="local" {target[$2 SUBSEP $3]=$4;next}
{invalid=1}
END {
 if(invalid)exit 2
 for(round=1;round<=NR;round++) {
  changed=0
  for(job in target) {
   split(job,location,SUBSEP)
   if(!(job in approved) && target[job] in shared_workflow) {
    approved[job]=1;shared_workflow[location[1]]=1;changed=1
   }
   if(!(job in unavailable) && target[job] in missing_workflow) {
    unavailable[job]=1;missing_workflow[location[1]]=1;changed=1
   }
  }
  if(!changed)break
 }
 for(job in entry) {
  if(job in approved)continue
  split(job,location,SUBSEP)
  print ((job in unavailable)?"blocked":"fail") "\t" location[1] ":" location[2]
 }
}
