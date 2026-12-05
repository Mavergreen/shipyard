# platform: host-agnostic
# spec: tests/policy-workflow-graph-test.sh -- explicit result facts, local call instances and source-declared outputs form a condition simulation, never execution proof.
BEGIN {FS="\t";manifest=ENVIRON["SHIPYARD_GRAPH_MANIFEST"];bundle=ENVIRON["SHIPYARD_GRAPH_BUNDLE"];context_file=ENVIRON["SHIPYARD_GRAPH_CONTEXT"];frame_count=0;total_nodes=0;leaf_total=0;scope=ENVIRON["SHIPYARD_GRAPH_SCOPE"];strict_step_outputs=1;bindings_file=ENVIRON["SHIPYARD_GRAPH_BINDINGS"];producer_file=ENVIRON["SHIPYARD_GRAPH_PRODUCERS"];trigger_file=ENVIRON["SHIPYARD_GRAPH_TRIGGERS"]}
function verify_gate_coverage(require_entry, wf,j,i,k,dep,step,found,covered,count,passing) {
 for(wf in workflow) {
  count=0
  for(i=0;i<job_count[wf];i++) {
   j=jobs[wf,i];found=0
   for(step=0;(wf SUBSEP "$/jobs/" j "/steps/" step) in kind;step++)if(bound_producer[wf,j,step]=="required-gate/v1")found=1
   if(!found)continue
   gate_job[wf,j]=1;count++;passing=1
   for(k=0;k<job_count[wf];k++) {
    dep=jobs[wf,k];if(dep==j)continue
    covered=0;for(step=0;step<need_count[wf,j];step++)if(needs[wf,j,step]==dep)covered=1
    if(!covered)passing=0
   }
   gate_verdict("required-gate-coverage","-",wf "/" j,passing,"aggregate gate must directly need every other workflow job")
  }
  if(wf==entry && require_entry)gate_verdict("required-gate-registered","-",wf,count>0,"entry requires a source-verified aggregate gate")
 }
}
function verify_gate_liveness(wf,instance,j,invoked,selected, step,passing) {
 if(!gate_job[wf,j] || !invoked)return
 passing=selected
 for(step=0;(wf SUBSEP "$/jobs/" j "/steps/" step) in kind;step++)if(bound_producer[wf,j,step]=="required-gate/v1") {
  if(!step_selected[case_index,instance "/" j,step] || step_actual_outcomes[case_index,instance "/" j,step]=="skipped")passing=0
 }
 gate_verdict("required-gate-liveness",case_name,instance "/" j,passing,"invoked workflow must execute its aggregate check")
}

function validate_graph_strategy(wf,j, base,i,path,field) {
 base="$/jobs/" j "/strategy"
 if(!((wf SUBSEP base) in kind))return
 if(kind[wf,base]!="map" || !((wf SUBSEP base "/matrix") in kind))fail("strategy requires a supported matrix mapping")
 if(scope!="job-conditions")fail("matrix tuple execution requires an explicit graph adapter")
 if(call[wf,j]!="")fail("reusable matrix invocation requires tuple-specific input/result bindings")
 for(i=0;i<node_count[wf];i++) {
  path=nodes[wf,i];if(index(path,base "/")!=1)continue
  field=substr(path,length(base)+2)
  if(index(field,"/")==0 && field!~/^(matrix|fail-fast|max-parallel)$/)fail("unsupported strategy field")
  if(kind[wf,path]=="scalar" && type[wf,path]=="string")inspect_field(value[wf,path],"^(github|needs|vars|inputs)$")
 }
}
function graph_matrix_declaration(wf,instance,j,selected, base,i,path,field,id,n) {
 base="$/jobs/" j "/strategy"
 if(!((wf SUBSEP base) in kind))return
 if(!selected) {print "matrix-skipped\t" enc(case_name) "\t" enc(instance "/" j) "\tcondition-before-expansion";return}
 matrix_source_begin(base "/matrix")
 for(i=0;i<node_count[wf];i++) {path=nodes[wf,i];matrix_source_add(kind[wf,path],path,type[wf,path],value[wf,path])}
 if(!matrix_definition)fail("matrix source declaration unavailable")
 matrix_expand(matrix_definition)
 print "matrix-declaration\t" enc(case_name) "\t" enc(instance "/" j) "\t" matrix_tuple_count "\taggregate-outcome-facts-only"
 for(n=0;n<matrix_tuple_count;n++)print "matrix-tuple\t" enc(case_name) "\t" enc(instance "/" j) "\t" n "\t" enc(json(matrix_tuple[n]))
 for(n=0;n<2;n++) {
  field=(n==0?"fail-fast":"max-parallel");path=base "/" field
  if(!((wf SUBSEP path) in kind))continue
  if(kind[wf,path]!="scalar")fail("strategy option must be a scalar or typed expression")
  id=(type[wf,path]=="string" && index(value[wf,path],"${{")?matrix_source_value(value[wf,path]):make(type[wf,path],value[wf,path]))
  if(field=="fail-fast" && types[id]!="boolean")fail("fail-fast must resolve to a boolean")
  if(field=="max-parallel" && (types[id]!="number" || values[id]!~/^[1-9][0-9]*$/ || values[id]+0>256))fail("max-parallel exceeds the supported positive integer bound")
  print "matrix-option\t" enc(case_name) "\t" enc(instance "/" j) "\t" field "\t" types[id] "\t" enc(values[id])
 }
}
function clone_object(object, id,i,key) {id=make("map","");for(i=0;i<sizes[object];i++) {key=order[object,i];put(id,labels[object,key],members[object,key])};return id}
function unknown_outputs() {unknown=make("map","");unavailable[unknown]="failed/cancelled output requires an explicit producer/status contract";return unknown}
function inspect_field(text,allowed, start,part,j,r,key) {
 for(r in references)delete references[r];reference_count=0;has_status=0
 inspection=1
 while((start=index(text,"${{"))>0) {
  text=substr(text,start+3);j=template_end(text);part=substr(text,1,j-1);evaluate_expression(part);text=substr(text,j+2)
 }
 inspection=0
 for(r=0;r<reference_count;r++) {key=reference_order[r];sub(/\/.*$/,"",key);if(key!~allowed)fail("expression context requires a registered producer adapter: " key)}
}
function condition_text(wf,path) {
 if(!((wf SUBSEP path) in kind) || type[wf,path]=="null")return "success()"
 if(kind[wf,path]!="scalar" || type[wf,path]!~/^(string|boolean)$/)fail("unsupported job condition")
 return value[wf,path]
}
function inspect_condition(text, r,key) {
 for(r in references)delete references[r];reference_count=0;inspection=1;evaluate_expression(text);inspection=0
 for(r=0;r<reference_count;r++) {key=reference_order[r];sub(/\/.*$/,"",key);if(key!~/^(github|needs|vars|inputs)$/)fail("unsupported job-condition context: " key)}
 return has_status
}
function validate_output_map(wf,path, i,p,name,rest) {
 if(!((wf SUBSEP path) in kind))return
 if(kind[wf,path]!="map")fail("job outputs must be a mapping")
 for(i=0;i<node_count[wf];i++) {
  p=nodes[wf,i];if(index(p,path "/")!=1)continue
  name=substr(p,length(path)+2)
  if(!identifier(name) || kind[wf,p]!="scalar" || type[wf,p]!="string")fail("unsupported job output identity/type")
  inspect_field(value[wf,p],(scope=="job-conditions"?"^(github|needs|vars|inputs)$":"^(github|needs|vars|inputs|steps)$"))
 }
}
function validate_workflow_outputs(wf, base,i,path,rest,n,pieces,name) {
 base="$/on/workflow_call/outputs"
 if(!((wf SUBSEP base) in kind))return
 if(kind[wf,base]!="map")fail("workflow outputs must be a mapping")
 for(i=0;i<node_count[wf];i++) {
  path=nodes[wf,i];if(index(path,base "/")!=1)continue
  rest=substr(path,length(base)+2);n=split(rest,pieces,"/");name=pieces[1]
  if(!identifier(name))fail("unsupported workflow output identity")
  if(n==1) {if(kind[wf,path]!="map" || kind[wf,path "/value"]!="scalar" || type[wf,path "/value"]!="string")fail("workflow output needs a string value")}
  else if(n==2 && pieces[2]~/^(value|description)$/ && kind[wf,path]=="scalar" && type[wf,path]=="string") {
   if(pieces[2]=="value")inspect_field(value[wf,path],"^(github|jobs|vars|inputs)$")
  }else fail("unsupported workflow output declaration")
 }
}
function visit_job(wf,j, i,dep) {
 if(mark[wf,j]==1)fail("workflow dependency cycle")
 if(mark[wf,j]==2)return
 mark[wf,j]=1
 for(i=0;i<need_count[wf,j];i++) {dep=needs[wf,j,i];if(!((wf SUBSEP dep) in known_job))fail("unknown needs job " dep);visit_job(wf,dep)}
 mark[wf,j]=2;topology[wf,top_count[wf]++]=j
}
function instances(wf,instance,depth, i,j,target) {
 if(depth>64 || instance in frame_workflow)fail("unsupported/repeated call instance")
 frame_workflow[instance]=wf;frame_order[frame_count++]=instance
 for(i=0;i<job_count[wf];i++) {
  j=jobs[wf,i];node_known[fold(instance "/" j)]=1;total_nodes++
  target=call[wf,j];if(target!="")instances(target,instance "/" j,depth+1);else {leaf_known[fold(instance "/" j)]=1;leaf_workflow[fold(instance "/" j)]=wf;leaf_job[fold(instance "/" j)]=j;leaf_total++}
 }
}
function proof_edge(node,dep) {if(!edge_seen[node,dep]++)proof_needs[node,proof_need_count[node]++]=dep;proof_node[node]=1;proof_node[dep]=1}
function proof_visit(node, i,dep,other) {
 if(proof_mark[node]==1)fail("recursive proof dependency cycle")
 if(proof_mark[node]==2)return
 proof_mark[node]=1
 for(i=0;i<proof_need_count[node];i++) {dep=proof_needs[node,i];proof_visit(dep);reaches[node,dep]=1;for(other in proof_node)if(reaches[dep,other])reaches[node,other]=1}
 proof_mark[node]=2
}
function precedes(pjob,pstep,cjob,cstep) {return pjob==cjob?pstep+0<cstep+0:reaches[cjob,pjob]}
function build_proof_graph( f,instance,wf,i,j,k,node,guard,target,step,key,path) {
 for(f=0;f<frame_count;f++) {
  instance=frame_order[f];wf=frame_workflow[instance]
  for(i=0;i<job_count[wf];i++) {
   j=jobs[wf,i];node=instance "/" j;target=call[wf,j];guard=(target!=""?node "/@entry":node)
   if(instance!="root")proof_edge(guard,instance "/@entry")
   for(k=0;k<need_count[wf,j];k++)proof_edge(guard,instance "/" needs[wf,j,k])
   if(target!="") {
    for(k=0;k<job_count[target];k++)proof_edge(node,node "/" jobs[target,k])
   }else {
    path="$/jobs/" j "/steps";step=0
    while((wf SUBSEP path "/" step) in kind) {
     if(!((wf SUBSEP j SUBSEP step) in bound_role))fail("missing reviewed recursive operation role")
     key=node SUBSEP step;operation_order[operation_count++]=key;operation_role[key]=bound_role[wf,j,step];role_count[operation_role[key]]++;step++
    }
   }
  }
 }
 for(node in proof_node)proof_visit(node)
 if(scope=="required-skip-policy" && !role_count["build"])fail("required skip analysis needs reviewed build operations")
 if(!operation_count || ((scope=="workflow-contracts" || scope=="publish-rebuilds" || scope=="required-skip-policy" || scope=="publish-eligible") && !role_count["publish"]))fail("required reviewed recursive operation roles are unavailable")
}
function load_step_model(wf,full_job,local_job, p,i) {
 for(p in kinds)delete kinds[p];for(p in types_model)delete types_model[p];for(p in value_model)delete value_model[p];for(p in source_line)delete source_line[p]
 model_count=0
 for(i=0;i<node_count[wf];i++) {p=nodes[wf,i];model_paths[model_count++]=p;kinds[p]=kind[wf,p];types_model[p]=type[wf,p];value_model[p]=value[wf,p];source_line[p]=lines[wf,p]}
 job_path[full_job]="$/jobs/" local_job
 for(i=0;(wf SUBSEP "$/jobs/" local_job "/steps/" i) in kind;i++)trusted_step_producer[full_job,i]=bound_producer[wf,local_job,i]
}
function inspect_caller_secrets(wf,j,full_job, i,path,name) {
 if((scope!="signing-key-isolation" && scope!="workflow-contracts") || case_event!~/^pull_request(_target)?$/)return
 path="$/jobs/" j "/secrets"
 if(!((wf SUBSEP path) in kind))return
 if(kind[wf,path]!="map")fail("bulk secret inheritance requires a secret-flow contract")
 load_step_model(wf,full_job,j);inspect_fields(path,case_name,full_job,"caller")
 for(i=0;i<node_count[wf];i++)if(index(nodes[wf,i],path "/")==1) {
  name=substr(nodes[wf,i],length(path)+2)
  if(fold(name)=="sparkle_private_key")isolation_fail=1
 }
}
function validate_step_facts( i,key,object,j,step_id,wf,local_job,k,path,found,output,name) {
 if(sizes[step_outcomes]!=leaf_total)fail("complete leaf step-result facts are required")
 for(i=0;i<sizes[step_outcomes];i++) {key=order[step_outcomes,i];if(!leaf_known[key] || types[members[step_outcomes,key]]!="list")fail("unknown/invalid leaf step-result facts")}
 for(i=0;i<sizes[step_outputs];i++) {
  key=order[step_outputs,i];if(!leaf_known[key])fail("outputs for unknown/caller job")
  object=required_member(step_outputs,key,"map");wf=leaf_workflow[key];local_job=leaf_job[key]
  for(j=0;j<sizes[object];j++) {
   step_id=order[object,j];found=0
   for(k=0;k<node_count[wf];k++) {path=nodes[wf,k];if(path~("^\\$/jobs/" local_job "/steps/[0-9]+/id$") && type[wf,path]=="string" && fold(value[wf,path])==step_id)found=1}
   if(!found)fail("outputs for unknown step identity")
   output=required_member(object,step_id,"map")
   for(k=0;k<sizes[output];k++) {name=order[output,k];if(!identifier(name) || types[members[output,name]]!="string")fail("step outputs require supported names and string values");print "assumption\t" enc(case_name) "\t" enc(labels[step_outputs,key]) "\t" enc(labels[object,step_id]) "\t" enc(labels[output,name]) "\tsupplied-step-output"}
  }
 }
}
function job_outputs(wf,j,state, i,path,name,id,out) {
 if(state=="skipped")return make("map","")
 if(state!="success")return unknown_outputs()
 out=make("map","");path="$/jobs/" j "/outputs"
 for(i=0;i<node_count[wf];i++) {
  if(index(nodes[wf,i],path "/")!=1)continue
  name=substr(nodes[wf,i],length(path)+2);id=template_value(value[wf,nodes[wf,i]])
  put(out,name,make("string",string(id)))
  print "output\t" enc(case_name) "\t" enc(active_instance) "\t" j "\t" name "\tstring\tdeclared-expression"
 }
 return out
}
function run_frame(wf,instance,invoked,input_object,depth, base_context,context,i,j,k,dep,dep_object,need_object,status_object,all_success,any_failure,text,explicit_status,selected,state,target,args,aggregate,declared,output_object,all_skipped,any_failed,any_cancelled,jobs_object,path,name,id) {
 if(depth>64)fail("graph nesting exceeds limit")
 base_context=clone_object(case_context)
 if(instance!="root")put(base_context,"inputs",input_object?input_object:make("map",""))
 all_skipped=1;any_failed=0;any_cancelled=0
 for(i=0;i<top_count[wf];i++) {
  j=topology[wf,i];root=clone_object(base_context);context=root
  need_object=make("map","");all_success=1;any_failure=0
  for(k=0;k<need_count[wf,j];k++) {
   dep=needs[wf,j,k];state=states[instance,dep]
   if(state!="success")all_success=0
   if(state=="failure" || ancestor_failure[instance,dep])any_failure=1
   dep_object=make("map","");put(dep_object,"result",make("string",state));put(dep_object,"outputs",outputs[instance,dep]);put(need_object,dep,dep_object)
  }
  ancestor_failure[instance,j]=any_failure
  status_object=make("map","");put(status_object,"success",boolean(all_success && !truth(cancelled_fact)));put(status_object,"failure",boolean(any_failure));put(status_object,"cancelled",cancelled_fact)
  put(root,"needs",need_object);put(root,"status",status_object)
  text=condition_text(wf,"$/jobs/" j "/if");explicit_status=inspect_condition(text)
  selected=0
  if(invoked && (explicit_status || (all_success && !truth(cancelled_fact))))selected=truth(evaluate_expression(text))
  graph_matrix_declaration(wf,instance,j,selected)
  declared=values[required_member(outcomes,instance "/" j,"string")];state=(selected?declared:"skipped")
  target=call[wf,j]
  if(target!="") {
   args=0
   if(selected) {
    inspect_caller_secrets(wf,j,instance "/" j)
    if(truth(cancelled_fact))fail("cancelled reusable invocation requires an explicit engine-result adapter")
    args=bind_input_args(wf,target,j,context,case_name "/" instance,0)
    if(!args)state="failure"
   }
   aggregate=run_frame(target,instance "/" j,selected && args,args,depth+1)
   root=context
   if(selected && args) {
    if(aggregate=="all-skipped") {
     if(scope=="required-skip-policy")fail("skip outcomes of an all-skipped reusable workflow need an engine-result adapter")
     if(declared!~/^(success|skipped)$/)fail("caller result contradicts skipped callee jobs")
     print "assumption\t" enc(case_name) "\t" enc(instance) "\t" j "\t" declared "\tall-skipped-engine-result"
    }else if(declared!=aggregate)fail("caller result contradicts simulated callee jobs")
   }
   output_object=(state=="skipped"?make("map",""):frame_outputs[instance "/" j])
  }else {
   root=context
   if(scope!="job-conditions") {
    load_step_model(wf,instance "/" j,j)
    if(selected) {inspect_fields("$/env",case_name,instance "/" j,"job");inspect_fields("$/jobs/" j "/env",case_name,instance "/" j,"job")}
    simulate_steps(instance "/" j,selected,state,case_name)
   }
   active_instance=instance;output_object=job_outputs(wf,j,state)
  }
  if(scope=="required-gates" || scope=="workflow-contracts")verify_gate_liveness(wf,instance,j,invoked,selected)
  states[instance,j]=state;proof_job_state[instance "/" j]=state;outputs[instance,j]=output_object
  if(state!="skipped")all_skipped=0
  if(state=="failure")any_failed=1
  if(state=="cancelled")any_cancelled=1
  print "job\t" enc(case_name) "\t" enc(instance) "\t" j "\t" state "\t" (selected?"eligible":"condition-or-prerequisite")
 }
 if(instance=="root")return "entry"
 if(!invoked) {frame_outputs[instance]=make("map","");return "skipped"}
 if(any_failed && any_cancelled)fail("mixed callee failure/cancellation requires an engine-result adapter")
 aggregate=(any_failed?"failure":any_cancelled?"cancelled":all_skipped?"all-skipped":"success")
 if(any_failed || any_cancelled) {frame_outputs[instance]=unknown_outputs();return aggregate}
 root=clone_object(base_context);jobs_object=make("map","")
 for(i=0;i<job_count[wf];i++) {j=jobs[wf,i];id=make("map","");put(id,"result",make("string",states[instance,j]));put(id,"outputs",outputs[instance,j]);put(jobs_object,j,id)}
 put(root,"jobs",jobs_object);output_object=make("map","");path="$/on/workflow_call/outputs"
 for(i=0;i<node_count[wf];i++) {
  name=nodes[wf,i];if(index(name,path "/")!=1)continue
  name=substr(name,length(path)+2);if(index(name,"/"))continue
  id=template_value(value[wf,path "/" name "/value"]);put(output_object,name,make("string",string(id)))
 }
 frame_outputs[instance]=output_object
 return aggregate
}
FILENAME==trigger_file {if($1=="trigger")publication_trigger[$2]=$3;next}
FILENAME==producer_file {if($1=="producer")bound_producer[$2,$3,$4]=$5;next}
FILENAME==bindings_file {if($1=="classification")bound_role[$2,$3,$4]=$5;next}
FILENAME==context_file {
 if($1~/^(map|list|scalar)$/) {
  path=decode($2);id=make($1=="scalar"?$3:$1,$1=="scalar"?decode($4):"");context_paths[path]=id
  if(path=="$")contexts_root=id
  else {parent=path;sub(/\/[^\/]*$/,"",parent);key=pointer_decode(substr(path,length(parent)+2));pid=context_paths[parent];if((pid SUBSEP fold(key)) in members)fail("case-insensitive context collision");put(pid,key,id)}
 }
 next
}
FILENAME==manifest {
 if($1=="identity" && $2=="entry")entry=$3
 if($1=="workflow") {workflow[$2]=1;file_workflow[bundle "/" $5]=$2}
 if($1=="call") {if($4!="local")fail("remote producer graph contract unavailable");call[$2,$3]=$5}
 next
}
{
 wf=file_workflow[FILENAME];if(wf=="")fail("unregistered workflow model")
 if($1!~/^(map|list|scalar)$/)next
 path=decode($2);kind[wf,path]=$1;type[wf,path]=$3;value[wf,path]=decode($4);lines[wf,path]=$NF;nodes[wf,node_count[wf]++]=path
 n=split(path,pieces,"/")
 if(n==3 && pieces[2]=="jobs") {
  j=pieces[3];if(!identifier(j) || $1!="map" || folded_job[wf,fold(j)]++)fail("invalid/colliding job identity")
  jobs[wf,job_count[wf]++]=j;known_job[wf,j]=1
 }
}
END {
 if(failed)exit 2
 if(!workflow[entry])fail("missing graph entry")
 for(wf in workflow) {
  signature(wf);secret_signature(wf);validate_workflow_outputs(wf)
  if(!job_count[wf])fail("workflow has no jobs")
  for(i=0;i<job_count[wf];i++) {
   j=jobs[wf,i];path="$/jobs/" j
   if((wf SUBSEP path "/continue-on-error") in kind)fail("job continuation requires an explicit graph adapter")
   validate_graph_strategy(wf,j)
   inspect_condition(condition_text(wf,path "/if"));validate_output_map(wf,path "/outputs")
   target=call[wf,j]
   if(target!="")for(k=0;k<node_count[wf];k++)if(index(nodes[wf,k],path "/with/")==1)inspect_field(value[wf,nodes[wf,k]],"^(github|needs|vars|inputs)$")
   path=path "/needs"
   if((wf SUBSEP path) in kind) {
    if(kind[wf,path]=="scalar" && type[wf,path]=="string" && value[wf,path]!="")needs[wf,j,need_count[wf,j]++]=value[wf,path]
    else if(kind[wf,path]=="list")for(k=0;(wf SUBSEP path "/" k) in kind;k++) {
     if(type[wf,path "/" k]!="string" || duplicate_need[wf,j,value[wf,path "/" k]]++)fail("invalid/repeated needs entry")
     needs[wf,j,need_count[wf,j]++]=value[wf,path "/" k]
    }else fail("unsupported needs declaration")
   }
  }
  for(i=0;i<job_count[wf];i++)visit_job(wf,jobs[wf,i])
 }
 for(wf in workflow)for(i=0;i<job_count[wf];i++) {j=jobs[wf,i];if(call[wf,j]!="") {bind_input_args(wf,call[wf,j],j,make("map",""),"declaration",1);validate_secret_bindings(wf,call[wf,j],j,"declaration")}}
 if(violations)exit 1
 if(scope=="required-gates" || scope=="workflow-contracts" || scope=="required-skip-policy")verify_gate_coverage(scope!="workflow-contracts")
 instances(entry,"root",0)
 if(scope=="workflow-contracts" || scope=="tree-clean-paired" || scope=="publish-rebuilds" || scope=="required-skip-policy" || scope=="publish-eligible")build_proof_graph()
 for(i=0;i<frame_count;i++)print "frame\t" enc(frame_order[i]) "\t" frame_workflow[frame_order[i]]
 cases=required_member(contexts_root,"cases","list");if(!sizes[cases])fail("empty scenario set")
 for(case_index=0;case_index<sizes[cases];case_index++) {
  scenario=members[cases,case_index];if(types[scenario]!="map")fail("scenario must be an object")
  case_name=values[required_member(scenario,"name","string")];if(case_name=="" || case_names[case_name]++)fail("invalid/repeated scenario name")
  case_context=required_member(scenario,"context","map");cancelled_fact=required_member(scenario,"cancelled","boolean");outcomes=required_member(scenario,"outcomes","map")
  for(i=0;i<sizes[case_context];i++) {key=order[case_context,i];if(key!~/^(github|vars|inputs)$/ || types[members[case_context,key]]!="map")fail("unsupported scenario root context")}
  if(sizes[outcomes]!=total_nodes)fail("complete instance/job result facts are required")
  for(i=0;i<sizes[outcomes];i++) {key=order[outcomes,i];if(!node_known[key] || types[members[outcomes,key]]!="string" || values[members[outcomes,key]]!~/^(success|failure|cancelled|skipped)$/)fail("unknown/invalid instance result fact")}
  isolation_fail=0;case_fail=0
  if(scope!="job-conditions") {step_outcomes=required_member(scenario,"step_outcomes","map");step_outputs=required_member(scenario,"step_outputs","map");validate_step_facts()}
  if(scope=="signing-key-isolation" || scope=="workflow-contracts" || scope=="required-skip-policy" || scope=="publish-eligible") {github=required_member(case_context,"github","map");case_event=values[required_member(github,"event_name","string")];if(scope=="workflow-contracts" || scope=="publish-eligible")case_ref=values[required_member(github,"ref","string")]}
  run_frame(entry,"root",scope!="publish-eligible" || publication_trigger[enc(case_name)]=="yes",0,0)
  if(scope=="workflow-contracts") {
   root=clone_object(case_context);github_context=required_member(root,"github","map");load_step_model(entry,"root","-")
   if(isolation_fail)emit_verdict("signing-key-pr-isolation","-","fail","eligible PR fields request the signing key")
   workflow_contracts()
  }
  if(scope=="tree-clean-paired")tree_clean_paired()
  if(scope=="publish-rebuilds")publish_rebuilds_case()
  if(scope=="required-skip-policy")required_skip_case()
  if(scope=="publish-eligible")publication_case()
  if(scope=="signing-key-isolation") {
   status=(case_event!~/^pull_request(_target)?$/?"not-applicable":isolation_fail?"fail":"pass")
   print "verdict\tsigning-key-pr-isolation\t" enc(case_name) "\t-\t" status "\teligible expression fields and caller bindings must not request the signing key on PRs"
   if(isolation_fail)violations=1
  }
 }
 if(scope=="tree-clean-paired")tree_clean_coverage()
 if(scope=="publish-rebuilds")publish_rebuilds_coverage()
 if(scope=="required-skip-policy" && !policy_fail)required_skip_coverage()
 if(scope=="publish-eligible" && !policy_fail)publication_coverage()
 exit (violations || policy_fail)?1:0
}
