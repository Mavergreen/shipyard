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
FILENAME==context {if($1~/^(map|list|scalar)$/)load_context_node();next}
FILENAME==model {
 if($1=="identity" && $2=="source-sha256")workflow_sha=$3
 if($1~/^(map|list|scalar)$/) {
  p=decode($2);kinds[p]=$1;types_model[p]=$3;value_model[p]=decode($4)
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
   p=base "/if";expression="success()"
   if(p in kinds) {
    if(kinds[p]!="scalar" || types_model[p]!~/^(string|boolean|null)$/)fail("unsupported job condition")
    if(types_model[p]!="null")expression=value_model[p]
   }
   sub(/^[ \r\n\t]+/,"",expression);sub(/[ \r\n\t]+$/,"",expression)
   if(substr(expression,1,3)=="${{") {if(substr(expression,length(expression)-1)!="}}")fail("unclosed condition");expression=substr(expression,4,length(expression)-5)}
   position=1;has_status=0;token();condition=logical_or(0);if(lexeme!="end")fail("trailing condition tokens")
   eligible=truth(condition) && (has_status || (all_success && !truth(cancelled_fact)))
   if(eligible)state=values[members[outcomes,fold(job)]];else state="skipped"
   states[case_index,job]=state
   print "job\t" enc(case_name) "\t" enc(job) "\t" state "\t" (eligible?"eligible":"condition-or-prerequisite")
  }
 }
}
