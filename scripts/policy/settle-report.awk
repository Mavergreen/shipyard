# platform: host-agnostic
# spec: tests/policy-settlement-readback-test.sh -- require independently matching branch, policy and package readback facts.
BEGIN {FS="\t"}
function bad(message) {failed=1;print message;exit 2}
function typed(path,type,want) {return K[path]=="scalar" && T[path]==type && ("exact:" V[path])==("exact:" want)}
function id(path) {return K[path]=="scalar" && T[path]=="number" && V[path]~/^[1-9][0-9]*$/}
function sha(v) {return length(v)==40 && v~/^[0-9a-f]+$/}
function expected_map(m,n,prefix,count, key) {
 if(K[prefix]!="map" || n!=count)bad("the current settings do not cover all reviewed settings")
 for(key in m)if(!typed(prefix key,mt[prefix,key],m[key]))bad("the current settings differ from the reviewed values")
}
FILENAME==review && $1=="identity" {
 if($2 in R)bad("the reviewed settlement identity is duplicated")
 R[$2]=$3;next
}
FILENAME==desired && $1=="desired" {
 # spec: tests/policy-settlement-readback-test.sh -- the configured auto-merge value comes from the native declaration.
 if($2=="automerge-enabled") {
  if($3!=repo || $4!="github-automerge" || $5!~/^(true|false)$/)bad("the declared auto-merge policy is unavailable")
  automerge_desired=$5
  automerge_count++
 }
 if($2=="remote-audit") {
  if($3!=repo || $5!~/^declared-contexts:/)bad("the source check context declaration is unavailable")
  checks_source=substr($5,length("declared-contexts:")+1)
  sub(/%0A$/,"",checks_source)
  source_checks++
 }
 if($2=="github-package-access")vm_required++
 if($2=="github-app-access")pins_required++
 next
}
FILENAME==settings {
 if($1=="scalar") {
  key=substr($2,2);repository_settings[key]=$4;mt["$/repository_settings",key]=$3;rs_count++
 }
 next
}
FILENAME==actions {
 if($1=="scalar") {
  key=substr($2,2);actions_settings[key]=$4;mt["$/actions_settings",key]=$3;as_count++
 }
 next
}
$1~/^(map|list|scalar)$/ {K[$2]=$1;T[$2]=$3;V[$2]=$4}
END {
 if(failed)exit 2
 if(K["$"]!="map" || !typed("$/schema","string","shipyard-settlement-readback/v1") ||
    !typed("$/execution_authority","string","none") || ("$/operations" in K) ||
    !typed("$/repository","string",repo) || !id("$/repository_id") ||
    !typed("$/repository_id","number",R["repository-id"]) || !id("$/organization_id"))
  bad("the readback does not identify the reviewed repository")
 branch="$/branches"
 if(K[branch]!="map" || !typed(branch "/main_revision","string",main) ||
    !typed(branch "/default","string","main") || R["retain-previous-default"]!="yes" ||
    R["previous-default"]=="" || R["previous-default"]=="main" || !sha(R["previous-default-revision"]) ||
    !typed(branch "/bootstrap","string",R["previous-default"]) ||
    !typed(branch "/bootstrap_revision","string",R["previous-default-revision"]))
  bad("main or the retained bootstrap branch differs from the review")
 if(K["$/bootstrap_open_pulls"]!="list" || ("$/bootstrap_open_pulls/0" in K))
  bad("the retained bootstrap branch still has open PRs or its inventory is incomplete")
 if(R["retarget-pulls"]=="")bad("the reviewed pull request inventory is unavailable")
 if(R["retarget-pulls"]!="-") {
  pull_count=split(R["retarget-pulls"],pulls,/%0A/)
  for(i=1;i<=pull_count;i++) {
   if(pulls[i]!~/^[1-9][0-9]*$/ || planned[pulls[i]]++)bad("the reviewed pull request list is invalid")
  }
 }
 if(K["$/retargeted_pulls"]!="list")bad("the retargeted PR readback is unavailable")
 for(i=0;((p="$/retargeted_pulls/" i) in K);i++) {
  n=V[p "/number"]
  if(K[p]!="map" || !id(p "/number") || !(n in planned) || observed[n]++ ||
     !typed(p "/state","string","open") || !typed(p "/base","string","main") ||
     !typed(p "/repository_id","number",R["repository-id"]))
   bad("an exact reviewed pull request is not observed open on main")
 }
 if(i!=pull_count)bad("the retargeted PR readback does not cover the full review")
 expected_map(repository_settings,rs_count,"$/repository_settings",10)
 expected_map(actions_settings,as_count,"$/actions_settings",2)
 if(automerge_count!=1 || !typed("$/repository_settings/allow_auto_merge","boolean",automerge_desired))
  bad("the observed auto-merge setting differs from the declared source policy")
 if(!typed("$/repository_settings/visibility","string","public") ||
    !typed("$/repository_settings/default_branch","string","main") ||
    !typed("$/repository_settings/delete_branch_on_merge","boolean","false") ||
    !typed("$/actions_settings/default_workflow_permissions","string","read") ||
    !typed("$/actions_settings/can_approve_pull_request_reviews","boolean","false"))
  bad("the readback differs from the required public retention and Actions settings")
 if(source_checks!=1 || checks_source=="" || checks_source!=R["required-checks"])
  bad("the reviewed named checks do not match declared main workflow contexts")
 protection="$/classic_protection"
 if(K[protection]!="map" || !typed(protection "/strict","boolean","false") ||
    !typed(protection "/enforce_admins","boolean","false") ||
    !typed(protection "/allow_force_pushes","boolean","false") ||
    !typed(protection "/allow_deletions","boolean","false") ||
    !typed(protection "/required_pull_request_reviews","null","null") ||
    !typed(protection "/restrictions","null","null"))
  bad("the complete classic protection settings are unavailable or differ")
 check_count=split(checks_source,contexts,/%0A/)
 for(i=1;i<=check_count;i++)expected_context[contexts[i]]=1
 if(K[protection "/contexts"]!="list" || K[protection "/checks"]!="list")
  bad("the protected context evidence is incomplete")
 for(i=0;((p=protection "/contexts/" i) in K);i++)
  if(T[p]!="string" || !(V[p] in expected_context) || seen_context[V[p]]++)
   bad("protected contexts differ from the reviewed workflow checks")
 if(i!=check_count)bad("the classic protection omits a required context")
 for(i=0;((p=protection "/checks/" i) in K);i++)
  if(K[p]!="map" || T[p "/context"]!="string" || !(V[p "/context"] in expected_context) ||
     seen_check[V[p "/context"]]++ || !(id(p "/app_id") || typed(p "/app_id","null","null")))
   bad("the reported classic check bindings are invalid")
 if(i!=check_count)bad("the classic check bindings are incomplete")
 if(vm_required && package_grant("$/package_access",repo,R["repository-id"],V["$/organization_id"],main,source)!="pass")
   bad("the declared VM package grant is unavailable or does not match the source")
 if(pins_required) {
  app="$/app_access"
  if(K[app]!="map" || !typed(app "/execution_authority","string","none") ||
     !typed(app "/source_revision","string",main) || !typed(app "/source_digest","string",source) ||
     !typed(app "/metadata/repository_id","number",R["repository-id"]) ||
     !typed(app "/metadata/organization_id","number",V["$/organization_id"]) ||
     T[app "/locator"]!="string" || V[app "/locator"]=="")
   bad("the declared Pins Bot grant is unavailable or does not match the source")
  print V[app "/locator"]
 }
}
