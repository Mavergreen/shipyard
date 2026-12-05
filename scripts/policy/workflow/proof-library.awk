# platform: host-agnostic
# spec: tests/policy-workflow-contracts-test.sh and tests/policy-workflow-graph-contracts-test.sh -- shared publication/proof/cleanup predicates consume source-bound operation roles.
function emit_verdict(rule,subject,status,message) {
 print "verdict\t" rule "\t" enc(case_name) "\t" enc(subject) "\t" status "\t" enc(message)
 if(status=="fail") {policy_fail=1;case_fail=1}
}
function check_concurrency( key,original,tagged,group,cancel,is_pr) {
 if(kinds["$/concurrency"]!="map" || types_model["$/concurrency/group"]!="string")fail("release concurrency requires a source-bound group mapping")
 is_pr=(case_event~/^pull_request(_target)?$/);key=(is_pr?"ref":"run_id")
 original=required_member(github_context,key,"string")
 if(values[original]=="" || (!is_pr && values[original]!~/^[1-9][0-9]*$/))fail("concurrency identity fact is missing or invalid")
 tagged=make("string","SHIPYARD_IDENTITY_SYMBOL");symbolic[tagged]=1;put(github_context,key,tagged)
 group=render_template(value_model["$/concurrency/group"])
 cancel=condition_value("$/concurrency/cancel-in-progress","false")
 if(types[cancel]!="boolean")fail("concurrency cancellation requires a boolean")
 if(!has_symbol(group))emit_verdict("release-concurrency","concurrency","fail",is_pr?"PR group does not preserve its ref identity":"non-PR group does not preserve its run identity")
 if(truth(cancel)!=is_pr)emit_verdict("release-concurrency","concurrency","fail",is_pr?"PR runs do not supersede their ref":"a non-PR run can be cancelled")
 put(github_context,key,original)
}
function healthy_publication_case(i,j,list,fact) {
 if(truth(cancelled_fact))return 0
 for(i=0;i<sizes[outcomes];i++)if(values[members[outcomes,order[outcomes,i]]]!="success")return 0
 for(i=0;i<sizes[step_outcomes];i++) {
  list=members[step_outcomes,order[step_outcomes,i]]
  for(j=0;j<sizes[list];j++) {fact=members[list,j];if(types[fact]!="string" || values[fact]!="success")return 0}
 }
 return 1
}
function feedback_required_role(role, i,key,parts,n) {
 for(i=0;i<operation_count;i++) {
  key=operation_order[i]
  if(operation_role[key]!=role)continue
  n++;split(key,parts,SUBSEP)
  if(!step_selected[case_index,parts[1],parts[2]] || step_actual_outcomes[case_index,parts[1],parts[2]]!="success")emit_verdict("feedback-required-proof",parts[1] "/" parts[2],"fail","healthy nonpublishing scenario did not select required " role)
 }
 if(!n)emit_verdict("feedback-required-proof","-","fail","nonpublishing scenario has no required " role " operation")
}
function workflow_contracts( policy,publishing,reuse,required,n,i,j,key,proof,parts,proofparts,job,step,selected,pubs,builds,portable,valid,scanned) {
 check_concurrency()
 policy=required_member(scenario,"policy","map");publishing=truth(required_member(policy,"publish","boolean"));reuse=truth(required_member(policy,"reuse","boolean"))
 required=required_member(policy,"required_roles","list");if(!sizes[required])fail("required proof roles must not be empty")
 for(i=0;i<sizes[required];i++) {
  proof=members[required,i]
  if(types[proof]!="string" || values[proof]!~/^(source|version|build|portable-proof|artifact-proof|native-proof|modern-smoke|sign|key-scan)$/ || !role_count[values[proof]])fail("required role has no operation: " values[proof])
 }
 if(!publishing && healthy_publication_case()) {
  feedback_required_role("build");feedback_required_role("portable-proof")
  for(i=0;i<sizes[required];i++) {
   proof=values[members[required,i]]
   if(proof!="build" && proof!="portable-proof")feedback_required_role(proof)
  }
 }
 for(i=0;i<operation_count;i++) {
  key=operation_order[i];split(key,parts,SUBSEP);job=parts[1];step=parts[2]
  selected=step_selected[case_index,job,step]
  if(operation_role[key]=="modern-smoke" && selected && !publishing)emit_verdict("smoke-only-publishing",job "/" step,"fail","modern smoke ran in a nonpublishing scenario")
  if(operation_role[key]=="sign" && selected) {
   if(!publishing || case_event~/^pull_request(_target)?$/)emit_verdict("publish-eligible",job "/" step,"fail","signing is eligible in a nonpublishing/PR scenario")
   if(step_actual_outcomes[case_index,job,step]=="skipped")continue
   scanned=0
   for(j=0;j<operation_count;j++) {
    proof=operation_order[j]
    if(operation_role[proof]!="key-scan")continue
    split(proof,proofparts,SUBSEP)
    if(precedes(job,step,proofparts[1],proofparts[2]) &&
       step_selected[case_index,proofparts[1],proofparts[2]] &&
       step_actual_outcomes[case_index,proofparts[1],proofparts[2]]!="skipped") {
     scanned=1;break
    }
   }
   if(!scanned)emit_verdict("key-scan-after-attempt",job "/" step,"fail","no subsequent scan has a non-skipped outcome after this signing attempt")
  }
  if(operation_role[key]!="publish" || !selected)continue
  pubs++
  for(proof in proof_job_state)if(reaches[job,proof] && proof_job_state[proof]~/^(failure|cancelled)$/)emit_verdict("publish-required-proof",job "/" step,"fail","publication bypasses failed or cancelled prerequisite: " proof)
  if(!publishing || !(case_event=="workflow_dispatch" || (case_event=="push" && case_ref=="refs/heads/main")))emit_verdict("publish-eligible",job "/" step,"fail","publishing is not authorized by this event/ref/decision")
  if(reuse)emit_verdict("publish-rebuilds",job "/" step,"fail","publishing scenario reuses earlier build evidence")
  builds=0;portable=0
  for(j=0;j<operation_count;j++) {
   proof=operation_order[j];split(proof,proofparts,SUBSEP)
   if(operation_role[proof] !~/^(source|version|build|portable-proof|artifact-proof|native-proof|modern-smoke|sign|key-scan)$/)continue
   if(operation_role[proof]=="build")builds++
   if(operation_role[proof]=="portable-proof")portable++
   valid=precedes(proofparts[1],proofparts[2],job,step) && step_selected[case_index,proofparts[1],proofparts[2]] && step_actual_outcomes[case_index,proofparts[1],proofparts[2]]=="success"
   if(!valid)emit_verdict(operation_role[proof]=="build"?"publish-rebuilds":"publish-required-proof",job "/" step,"fail","required " operation_role[proof] " did not successfully precede publication: " proofparts[1] "/" proofparts[2])
  }
  if(!builds || !portable)emit_verdict("publish-required-proof",job "/" step,"fail","publication lacks a fresh build and portable proof")
 }
 if(publishing && !pubs && healthy_publication_case())emit_verdict("publish-eligible","-","fail","all supplied outcome facts succeed, but the publishing scenario reaches no publisher")
 if(!case_fail)emit_verdict("workflow-case-contracts","-","pass","reviewed roles satisfy this explicit scenario; execution and complete scenario coverage are separate proof")
}

# spec: tests/policy-publish-rebuilds-test.sh -- a release cannot claim a prior run as evidence for its own reviewed build.
function publish_rebuilds_case(policy,publishing,reuse,i,j,key,proof,parts,build_parts,job,step,builds,valid,selected) {
 policy=required_member(scenario,"policy","map")
 publishing=truth(required_member(policy,"publish","boolean"))
 reuse=truth(required_member(policy,"reuse","boolean"))
 for(i=0;i<operation_count;i++) {
  key=operation_order[i]
  if(operation_role[key]!="publish")continue
  split(key,parts,SUBSEP);job=parts[1];step=parts[2]
  if(!step_selected[case_index,job,step])continue
  selected=1
  if(publishing && !truth(cancelled_fact) && step_actual_outcomes[case_index,job,step]=="success")publish_covered[key]=1
  builds=0;valid=1
  for(j=0;j<operation_count;j++) {
   proof=operation_order[j]
   if(operation_role[proof]!="build")continue
   builds++
   split(proof,build_parts,SUBSEP)
   if(!precedes(build_parts[1],build_parts[2],job,step) ||
      !step_selected[case_index,build_parts[1],build_parts[2]] ||
      step_actual_outcomes[case_index,build_parts[1],build_parts[2]]!="success")valid=0
  }
  if(reuse)emit_verdict("publish-rebuilds",job "/" step,"fail","publication uses an earlier run's build evidence")
  else if(!builds || !valid)emit_verdict("publish-rebuilds",job "/" step,"fail","a successful fresh build does not precede publication")
  else emit_verdict("publish-rebuilds",job "/" step,"pass","every reviewed build successfully preceded this publication with no earlier run reused")
 }
 if(publishing && reuse && !selected)
  emit_verdict("publish-rebuilds","-","fail","the publishing decision selected reuse of an earlier run")
}
function publish_rebuilds_coverage(i,key,parts) {
 for(i=0;i<operation_count;i++) {
  key=operation_order[i]
  if(operation_role[key]!="publish" || publish_covered[key])continue
  split(key,parts,SUBSEP)
  fail("missing successful publishing scenario for " parts[1] "/" parts[2])
 }
}
