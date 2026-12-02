# platform: host-agnostic
# spec: tests/policy-workflow-events-test.sh -- validate graph structure, bind explicit outcomes, and apply implicit/explicit status conditions to each job.
function visit(job, i,dep) {
 if(mark[job]==1)fail("workflow dependency cycle at " job)
 if(mark[job]==2)return
 mark[job]=1
 for(i=0;i<need_count[job];i++) {dep=needs[job,i];if(!(dep in job_path))fail("unknown needs job " dep);visit(dep)}
 for(i=0;i<need_count[job];i++) {dep=needs[job,i];reaches[job,dep]=1;for(reachable in job_path)if(reaches[dep,reachable])reaches[job,reachable]=1}
 mark[job]=2;topology[top_count++]=job
}
function load_context_node( path,id,parent,key,pid) {
 path=decode($2);id=make($1=="scalar"?$3:$1,$1=="scalar"?decode($4):"");paths[path]=id
 if(path=="$")contexts_root=id
 else {parent=path;sub(/\/[^\/]*$/,"",parent);key=pointer_decode(substr(path,length(parent)+2));pid=paths[parent];if((pid SUBSEP fold(key)) in members)fail("case-insensitive context key collision");put(pid,key,id)}
}
function precedes(pjob,pstep,cjob,cstep) {return pjob==cjob?pstep+0<cstep+0:reaches[cjob,pjob]}
FILENAME==bindings {
 if($1=="identity" && $2=="source-sha256")bindings_source_sha=$3
 if($1=="classification") {key=$2 SUBSEP $3;operation_order[operation_count++]=key;operation_role[key]=$4;role_count[$4]++}
 next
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
 if(scope=="workflow-contracts" && (bindings_source_sha!=workflow_sha || !operation_count || !role_count["publish"]))fail("reviewed publication bindings are unavailable")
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
  isolation_fail=0;case_fail=0
  if(scope=="signing-key-isolation" || scope=="workflow-contracts") {
   github_context=required_member(root,"github","map");case_event=values[required_member(github_context,"event_name","string")]
   if(scope=="workflow-contracts")case_ref=values[required_member(github_context,"ref","string")]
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
   states[case_index,job]=state;proof_job_state[job]=state
   if(scope!="job-conditions") {
    if(eligible) {inspect_fields("$/env",case_name,job,"job");inspect_fields(base "/env",case_name,job,"job")}
    simulate_steps(job,eligible,state,case_name)
   }
   print "job\t" enc(case_name) "\t" enc(job) "\t" state "\t" (eligible?"eligible":"condition-or-prerequisite")
  }
  if(scope=="workflow-contracts") {if(isolation_fail)emit_verdict("signing-key-pr-isolation","-","fail","eligible PR fields request the signing key");workflow_contracts()}
  if(scope=="signing-key-isolation") {
   verdict=(case_event!~/^pull_request(_target)?$/?"not-applicable":isolation_fail?"fail":"pass")
   print "verdict\tsigning-key-pr-isolation\t" enc(case_name) "\t-\t" verdict "\teligible expression fields must not request the signing key on PRs"
   if(isolation_fail)policy_fail=1
  }
 }
 if(policy_fail)exit 1
}
