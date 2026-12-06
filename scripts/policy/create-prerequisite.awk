# platform: host-agnostic
# spec: tests/policy-create-eligibility-test.sh -- bind a supplied Fleet namespace observation to the named proposal.
BEGIN {
 FS=OFS="\t"
 n=split("schema command generated evidence_kind execution_authority repository repository_id organization_id actor actor_id status observation_stage provider_http_status create_prerequisite reason",names," ")
 for(i=1;i<=n;i++)allowed["$/" names[i]]=1
}
function scalar(path,kind) {return (path in T) && T[path]==kind}
function exact(path,kind,want) {return scalar(path,kind) && ("@" V[path])==("@" want)}
function positive(path) {return scalar(path,"number") && V[path]~/^[1-9][0-9]*$/}
$1=="map" && $2=="$" {maps++;next}
$1~/^(map|list|scalar)$/ {
 if($1!="scalar" || !($2 in allowed) || ($2 in T))bad=1
 T[$2]=$3;V[$2]=$4
}
END {
 if(bad || maps!=1 || !exact("$/schema","string","fleet/v1") || !exact("$/command","string","preflight") ||
    !exact("$/evidence_kind","string","create-prerequisite/v1") || !exact("$/execution_authority","string","none") ||
    !exact("$/repository","string",repository) || !exact("$/create_prerequisite","string","blocked") ||
    !scalar("$/generated","string") || length(V["$/generated"])!=20 || V["$/generated"]!~/^[0-9-]+T[0-9:]+Z$/ ||
    !scalar("$/status","string") || !scalar("$/observation_stage","string") || !scalar("$/reason","string") ||
    V["$/reason"]=="")exit 2
 stage=V["$/observation_stage"];status=V["$/status"];http=V["$/provider_http_status"]
 if(("$/provider_http_status" in T) && (!scalar("$/provider_http_status","number") || http!~/^[1-5][0-9][0-9]$/))exit 2
 actor="-";actor_id="-";repo_id="-";org_id="-"
 if(stage=="repository") {
  if(!scalar("$/actor","string") || V["$/actor"]!~/^[A-Za-z0-9][A-Za-z0-9-]*$/ ||
     length(V["$/actor"])>39 || !positive("$/actor_id"))exit 2
  actor=V["$/actor"];actor_id=V["$/actor_id"]
 } else if((stage!="actor" && stage!="credential") || ("$/actor" in T) || ("$/actor_id" in T))exit 2
 if(status=="present") {
  if(stage!="repository" || !positive("$/repository_id") || !positive("$/organization_id") || http!="")exit 2
  repo_id=V["$/repository_id"];org_id=V["$/organization_id"]
 } else {
  if(("$/repository_id" in T) || ("$/organization_id" in T))exit 2
  if(status=="denied" && ((http!=401 && http!=403) || stage=="credential"))exit 2
  if(status=="ambiguous-not-found" && (stage!="repository" || http!=404))exit 2
  if(status=="unavailable" && (http==401 || http==403 || (stage=="repository" && http==404)))exit 2
  if(status!="denied" && status!="ambiguous-not-found" && status!="unavailable")exit 2
  if(stage=="credential" && http!="")exit 2
 }
 print status,actor,actor_id,repo_id,org_id,V["$/generated"]
}
