# platform: host-agnostic
# spec: tests/policy-workflow-events-test.sh -- validate graph structure, bind explicit outcomes, and apply implicit/explicit status conditions to each job.
function visit(job, i,dep) {
 if(mark[job]==1)fail("workflow dependency cycle at " job)
 if(mark[job]==2)return
 mark[job]=1
 for(i=0;i<need_count[job];i++) {dep=needs[job,i];if(!(dep in job_path))fail("unknown needs job " dep);visit(dep)}
 mark[job]=2;topology[top_count++]=job
}
function required_member(object,key,type, id) {
 if(!((object SUBSEP fold(key)) in members))fail("missing scenario fact " key)
 id=members[object,fold(key)];if(types[id]!=type)fail("invalid scenario fact type " key);return id
}
function load_context_node( path,id,parent,key,pid) {
 path=decode($2);id=make($1=="scalar"?$3:$1,$1=="scalar"?decode($4):"");paths[path]=id
 if(path=="$")contexts_root=id
 else {parent=path;sub(/\/[^\/]*$/,"",parent);key=pointer_decode(substr(path,length(parent)+2));pid=paths[parent];if((pid SUBSEP fold(key)) in members)fail("case-insensitive context key collision");put(pid,key,id)}
}
function condition_value(path, default_expression, text) {
 text=default_expression
 if(path in kinds) {
  if(kinds[path]!="scalar" || types_model[path]!~/^(string|boolean|null)$/)fail("unsupported condition at " path)
  if(types_model[path]!="null")text=value_model[path]
 }
 return evaluate_expression(text)
}
function evaluate_expression(text, result) {
 expression=text
 sub(/^[ \r\n\t]+/,"",expression);sub(/[ \r\n\t]+$/,"",expression)
 if(substr(expression,1,3)=="${{") {if(substr(expression,length(expression)-1)!="}}")fail("unclosed condition");expression=substr(expression,4,length(expression)-5)}
 position=1;has_status=0;token();result=logical_or(0);if(lexeme!="end")fail("trailing condition tokens")
 return result
}
function inspect_template(path,case_name,job,step, text,start,j,c,quoted,part,r,reference) {
 text=value_model[path]
 while((start=index(text,"${{"))>0) {
  text=substr(text,start+3);quoted=0
  for(j=1;j<=length(text);j++) {
   c=substr(text,j,1)
   if(c=="\047") {if(quoted && substr(text,j+1,1)=="\047") {j++;continue};quoted=!quoted}
   if(!quoted && substr(text,j,2)=="}}")break
  }
  if(j>length(text))fail("unclosed expression template at " path)
  part=substr(text,1,j-1)
  for(r in references)delete references[r]
  reference_count=0;inspection=1;evaluate_expression(part);inspection=0
  for(r=0;r<reference_count;r++) {
   reference=reference_order[r]
   print "reference\t" enc(case_name) "\t" enc(job) "\t" step "\t" enc(path) "\t" enc(reference) "\t" source_line[path]
   if(scope=="signing-key-isolation" && case_event~/^pull_request(_target)?$/) {
    if(reference=="secrets/*")fail("dynamic PR secret reference requires a trusted producer contract")
    if(reference=="secrets" || reference=="secrets/sparkle_private_key")isolation_fail=1
   }
  }
  text=substr(text,j+2)
 }
}
function inspect_fields(prefix,case_name,job,step, path,node_index) {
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
   outputs_object=(selected && ((outputs_facts SUBSEP fold(step_id)) in members)?required_member(outputs_facts,step_id,"map"):make("map",""))
   put(status_object,"outputs",outputs_object);put(steps_object,step_id,status_object)
  }
  if(selected)inspect_fields(step,case_name,job,i)
  print "step\t" enc(case_name) "\t" enc(job) "\t" i "\t" outcome "\t" conclusion "\t" (selected?"eligible":"condition-or-prerequisite")
 }
 if(job_eligible && job_state=="success" && (prior_failure || prior_cancelled))fail("job success contradicts non-tolerated step failure/cancellation: " job)
}
FILENAME==context {if($1~/^(map|list|scalar)$/)load_context_node();next}
FILENAME==model {
 if($1=="identity" && $2=="source-sha256")workflow_sha=$3
 if($1~/^(map|list|scalar)$/) {
  p=decode($2);model_paths[model_count++]=p;kinds[p]=$1;types_model[p]=$3;value_model[p]=decode($4);source_line[p]=$NF
  parts_count=split(p,parts,"/")
  if(parts_count==3 && parts[1]=="$" && parts[2]=="jobs") {
   job=pointer_decode(parts[3]);if(job!~/^[A-Za-z_][A-Za-z0-9_-]*$/ || $1!="map")fail("invalid workflow job")
   if(fold(job) in job_fold)fail("case-insensitive job identity collision");jobs[job_count++]=job;job_path[job]=p;job_fold[fold(job)]=job
  }
 }
 next
}
END {
 if(failed)exit 2
 if(kinds["$/jobs"]!="map" || !job_count)fail("workflow has no jobs")
 for(j=0;j<job_count;j++) {
  job=jobs[j];base=job_path[job]
  if((base "/uses") in kinds)fail("reusable workflow requires an explicit trusted producer/model adapter: " job)
  p=base "/needs"
  if(!(p in kinds))continue
  if(kinds[p]=="scalar") {if(types_model[p]!="string" || value_model[p]=="")fail("invalid needs scalar");needs[job,need_count[job]++]=value_model[p]}
  else if(kinds[p]=="list") {
   for(i=0;(p "/" i) in kinds;i++) {if(types_model[p "/" i]!="string")fail("needs must name jobs");dep=value_model[p "/" i];if(duplicate_need[job,dep]++)fail("duplicate needs entry");needs[job,need_count[job]++]=dep}
  } else if(p in kinds)fail("invalid needs structure")
 }
 for(j=0;j<job_count;j++)visit(jobs[j])
 cases=required_member(contexts_root,"cases","list");if(!sizes[cases])fail("scenario set must not be empty")
 for(case_index=0;case_index<sizes[cases];case_index++) {
  scenario=members[cases,case_index];if(types[scenario]!="map")fail("scenario must be an object")
  case_name=values[required_member(scenario,"name","string")];if(case_name=="" || case_names[case_name]++)fail("scenario name must be nonempty and unique")
  root=required_member(scenario,"context","map");outcomes=required_member(scenario,"outcomes","map")
  outputs=required_member(scenario,"outputs","map");cancelled_fact=required_member(scenario,"cancelled","boolean")
  if(scope!="job-conditions") {step_outcomes=required_member(scenario,"step_outcomes","map");step_outputs=required_member(scenario,"step_outputs","map")}
  isolation_fail=0
  if(scope=="signing-key-isolation") {
   github_context=required_member(root,"github","map");case_event=values[required_member(github_context,"event_name","string")]
  }
  for(j=0;j<sizes[outcomes];j++)if(!(order[outcomes,j] in job_fold))fail("outcome for unknown job")
  for(j=0;j<sizes[outputs];j++)if(!(order[outputs,j] in job_fold))fail("outputs for unknown job")
  for(j=0;j<job_count;j++) {
   job=jobs[j];outcome=required_member(outcomes,job,"string")
   if(values[outcome]!~/^(success|failure|cancelled|skipped)$/)fail("unknown job outcome")
  }
  for(j=0;j<top_count;j++) {
   job=topology[j];base=job_path[job];all_success=1;any_failure=0
   needs_object=make("map","")
   for(i=0;i<need_count[job];i++) {
    dep=needs[job,i];dep_state=states[case_index,dep]
    if(dep_state!="success")all_success=0
    if(dep_state=="failure" || inherited_failure[case_index,dep])any_failure=1
    dep_object=make("map","");put(dep_object,"result",make("string",dep_state))
    if(dep_state!="skipped" && ((outputs SUBSEP fold(dep)) in members))output_object=required_member(outputs,dep,"map");else output_object=make("map","")
    put(dep_object,"outputs",output_object);put(needs_object,dep,dep_object)
   }
   inherited_failure[case_index,job]=any_failure
   status_object=make("map","");put(status_object,"success",boolean(all_success && !truth(cancelled_fact)));put(status_object,"failure",boolean(any_failure));put(status_object,"cancelled",cancelled_fact)
   put(root,"needs",needs_object);put(root,"status",status_object)
   condition=condition_value(base "/if","success()")
   eligible=truth(condition) && (has_status || (all_success && !truth(cancelled_fact)))
   if(eligible)state=values[members[outcomes,fold(job)]];else state="skipped"
   states[case_index,job]=state
   if(scope!="job-conditions") {
    if(eligible) {inspect_fields("$/env",case_name,job,"job");inspect_fields(base "/env",case_name,job,"job")}
    simulate_steps(job,eligible,state,case_name)
   }
   print "job\t" enc(case_name) "\t" enc(job) "\t" state "\t" (eligible?"eligible":"condition-or-prerequisite")
  }
  if(scope=="signing-key-isolation") {
   verdict=(case_event!~/^pull_request(_target)?$/?"not-applicable":isolation_fail?"fail":"pass")
   print "verdict\tsigning-key-pr-isolation\t" enc(case_name) "\t-\t" verdict "\teligible expression fields must not request the signing key on PRs"
   if(isolation_fail)policy_fail=1
  }
 }
 if(policy_fail)exit 1
}
