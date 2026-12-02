# platform: host-agnostic
# spec: tests/policy-workflow-steps-test.sh and tests/policy-workflow-graph-steps-test.sh -- one step/condition/reference engine serves both source-bound simulators.
function condition_value(path, default_expression, text) {
 text=default_expression
 if(path in kinds) {
  if(kinds[path]!="scalar" || types_model[path]!~/^(string|boolean|null)$/)fail("unsupported condition at " path)
  if(types_model[path]!="null")text=value_model[path]
 }
 return evaluate_expression(text)
}
function inspect_template(path,case_name,job,step, text,start,j,c,quoted,part,r,reference) {
 text=value_model[path]
 while((start=index(text,"${{"))>0) {
  text=substr(text,start+3);quoted=0
  j=template_end(text)
  part=substr(text,1,j-1)
  for(r in references)delete references[r]
  reference_count=0;inspection=1;evaluate_expression(part);inspection=0
  for(r=0;r<reference_count;r++) {
   reference=reference_order[r]
   if(reference=="jobs" || index(reference,"jobs/")==1)fail("jobs context is only supported for reusable workflow outputs")
   print "reference\t" enc(case_name) "\t" enc(job) "\t" step "\t" enc(path) "\t" enc(reference) "\t" source_line[path]
   if((scope=="signing-key-isolation" || scope=="workflow-contracts") && case_event~/^pull_request(_target)?$/) {
    if(reference=="secrets/*")fail("dynamic PR secret reference requires a trusted producer contract")
    if(reference=="secrets" || reference=="secrets/sparkle_private_key")isolation_fail=1
   }
  }
  text=substr(text,j+2)
 }
}
function inspect_fields(prefix,case_name,job,step, path,node_index) {
 if((prefix in kinds) && kinds[prefix]!="map")fail("unsupported expression-field container")
 for(node_index=0;node_index<model_count;node_index++) {path=model_paths[node_index];if(kinds[path]=="scalar" && index(path,prefix "/")==1 && path!=prefix "/if")inspect_template(path,case_name,job,step)
 }
}
function simulate_steps(job,job_eligible,job_state,case_name, parent,list,facts,outputs_facts,n,i,step,step_id,status_object,steps_object,outputs_object,prior_failure,prior_cancelled,condition,selected,outcome,conclusion,coe,declared,has_run,has_uses) {
 parent=job_path[job] "/steps"
 if(kinds[parent]!="list")fail("step scope requires a configured steps list: " job)
 facts=required_member(step_outcomes,job,"list");steps_object=make("map","")
 outputs_facts=((step_outputs SUBSEP fold(job)) in members?required_member(step_outputs,job,"map"):make("map",""))
 n=0;while((parent "/" n) in kinds)n++
 if(sizes[facts]!=n || n==0)fail("complete step outcome facts are required for " job)
 for(i=0;i<n;i++) {
  declared=members[facts,i]
  if(types[declared]!="string" || values[declared]!~/^(success|failure|cancelled|skipped)$/)fail("invalid step outcome")
  step=parent "/" i
  if(kinds[step]!="map")fail("step must be a mapping")
  has_run=((step "/run") in kinds);has_uses=((step "/uses") in kinds)
  if(has_run==has_uses)fail("step requires exactly one run or uses entry")
  status_object=make("map","");put(status_object,"success",boolean(!prior_failure && !prior_cancelled && !truth(cancelled_fact)));put(status_object,"failure",boolean(prior_failure));put(status_object,"cancelled",boolean(prior_cancelled || truth(cancelled_fact)))
  put(root,"status",status_object);put(root,"steps",steps_object)
  condition=condition_value(step "/if","success()")
  selected=job_eligible && truth(condition) && (has_status || (!prior_failure && !prior_cancelled && !truth(cancelled_fact)))
  if(selected)verify_step_producer(job,i,step,declared)
  outcome=(selected?values[declared]:"skipped");conclusion=outcome
  if(outcome=="failure") {
   coe=condition_value(step "/continue-on-error","false")
   if(types[coe]!="boolean")fail("continue-on-error requires a boolean")
   if(truth(coe))conclusion="success";else prior_failure=1
  }
  if(outcome=="cancelled")prior_cancelled=1
  if((step "/id") in kinds) {
   step_id=value_model[step "/id"]
   if(types_model[step "/id"]!="string" || step_id!~/^[A-Za-z_][A-Za-z_0-9-]*$/ || ((steps_object SUBSEP fold(step_id)) in members))fail("invalid/duplicate step id")
   status_object=make("map","");put(status_object,"outcome",make("string",outcome));put(status_object,"conclusion",make("string",conclusion))
   if(selected && ((outputs_facts SUBSEP fold(step_id)) in members))outputs_object=required_member(outputs_facts,step_id,"map")
   else {outputs_object=make("map","");if(selected && strict_step_outputs)unavailable[outputs_object]="explicit step-output producer facts are required"}
   put(status_object,"outputs",outputs_object);put(steps_object,step_id,status_object)
  }
  step_selected[case_index,job,i]=selected;step_conclusions[case_index,job,i]=conclusion;step_actual_outcomes[case_index,job,i]=outcome
  if(selected)inspect_fields(step,case_name,job,i)
  print "step\t" enc(case_name) "\t" enc(job) "\t" i "\t" outcome "\t" conclusion "\t" (selected?"eligible":"condition-or-prerequisite")
 }
 if(job_eligible && job_state=="success" && (prior_failure || prior_cancelled))fail("job success contradicts non-tolerated step failure/cancellation: " job)
}
