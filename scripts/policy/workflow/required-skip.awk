# platform: host-agnostic
# spec: tests/policy-required-skip-test.sh -- prove the workflow's skip boundary using simulated states and source-bound aggregate, build, collect and publish operations.
function operation_succeeded(job,step) {
 return proof_job_state[job]=="success" && step_actual_outcomes[case_index,job,step]=="success"
}
function verify_skip_aggregates(healthy,reuse, i,j,k,wf,job,dep,root_job,skipped,passing) {
 for(i=0;i<frame_count;i++) {
  wf=frame_workflow[frame_order[i]]
  for(j=0;j<job_count[wf];j++) {
   job=jobs[wf,j];if(!gate_job[wf,job])continue
   root_job=frame_order[i] "/" job;skipped=0;passing=1
   for(k=0;k<need_count[wf,job];k++) {
    dep=states[frame_order[i],needs[wf,job,k]]
    if(dep=="skipped")skipped=1
    if(!required_gate_passes("scalar","string",dep))passing=0
   }
   if(!passing) {
    if(proof_job_state[root_job]=="success")emit_verdict("required-skip-policy",root_job,"fail","aggregate gate accepted failed or cancelled work")
    continue
   }
   if(healthy && skipped && frame_order[i]=="root") {
    passing=proof_job_state[root_job]=="success"
    for(k=0;(wf SUBSEP "$/jobs/" job "/steps/" k) in kind;k++)
     if(bound_producer[wf,job,k]=="required-gate/v1" && !operation_succeeded(root_job,k))passing=0
    if(passing) {
     emit_verdict("required-skip-policy",root_job,"pass","the native aggregate gate accepted skipped dependencies")
     if(reuse)covered_reuse_gate=1
    } else emit_verdict("required-skip-policy",root_job,"fail","a healthy run with skipped dependencies did not pass its native aggregate gate")
   }
  }
 }
}
function required_skip_case( policy,publishing,reuse,healthy,feedback,i,j,key,proof,parts,proofparts,role,job,step,state,satisfied,required,passed,builds_ready) {
 policy=required_member(scenario,"policy","map")
 publishing=truth(required_member(policy,"publish","boolean"));reuse=truth(required_member(policy,"reuse","boolean"))
 healthy=healthy_publication_case()
 feedback=healthy && !publishing && !reuse && case_event=="pull_request"
 if(publishing && reuse)emit_verdict("required-skip-policy","-","fail","publishing cannot use earlier-run build evidence")
 if(feedback)covered_feedback=1
 builds_ready=1
 for(i=0;i<operation_count;i++) {
  key=operation_order[i]
  if(operation_role[key]!="build")continue
  split(key,parts,SUBSEP)
  if(!operation_succeeded(parts[1],parts[2]))builds_ready=0
 }
 for(i=0;i<operation_count;i++) {
  key=operation_order[i];role=operation_role[key]
  split(key,parts,SUBSEP);job=parts[1];step=parts[2];state=proof_job_state[job]
  if(role=="build" || role=="modern-smoke") {
   if(feedback && role=="build" && !operation_succeeded(job,step))emit_verdict("required-skip-policy",job "/" step,"fail","a healthy pull request without reuse must build")
   if(healthy && !publishing && role=="modern-smoke") {
    if(state=="skipped" || !step_selected[case_index,job,step])covered_smoke_skip[key]=1
    else emit_verdict("required-skip-policy",job "/" step,"fail","modern smoke ran when publication was disabled")
   }
   if(healthy && publishing && (role=="build" || builds_ready) &&
      (state=="skipped" || !step_selected[case_index,job,step]))covered_shipping_skip[key]=1
   if(healthy && reuse && !publishing && role=="build" && state=="skipped")covered_reuse=1
  }
  if(role!~/^(collect|publish)$/ || !step_selected[case_index,job,step])continue
  if(role=="publish" && !publishing)emit_verdict("required-skip-policy",job "/" step,"fail","publication ran when disabled")
  satisfied=1;required=0
  for(j=0;j<operation_count;j++) {
   proof=operation_order[j]
   if(operation_role[proof]!="build" && !(role=="publish" && operation_role[proof]=="modern-smoke"))continue
   required++;split(proof,proofparts,SUBSEP)
   passed=(precedes(proofparts[1],proofparts[2],job,step) && operation_succeeded(proofparts[1],proofparts[2]))
   if(!passed)satisfied=0
  }
  if(!required || !satisfied)emit_verdict("required-skip-policy",job "/" step,"fail",role " did not wait for fresh successful required work")
  else {
   emit_verdict("required-skip-policy",job "/" step,"pass",role " required fresh successful work")
   if(healthy && publishing && operation_succeeded(job,step))covered_fresh[key]=1
  }
 }
 verify_skip_aggregates(healthy,reuse)
}
function required_skip_coverage(i,key,parts,role) {
 if(!covered_feedback || !covered_reuse || !covered_reuse_gate)fail("missing healthy pull-request build and aggregate reuse scenarios")
 for(i=0;i<operation_count;i++) {
  key=operation_order[i];role=operation_role[key];split(key,parts,SUBSEP)
  if(role~/^(collect|publish)$/ && !covered_fresh[key])fail("missing successful fresh release scenario for " parts[1] "/" parts[2])
  if(role~/^(build|modern-smoke)$/ && !covered_shipping_skip[key])fail("missing publishing scenario with skipped prerequisite " parts[1] "/" parts[2])
  if(role=="modern-smoke" && !covered_smoke_skip[key])fail("missing nonpublishing smoke skip scenario for " parts[1] "/" parts[2])
 }
}
