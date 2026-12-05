# platform: host-agnostic
# spec: tests/policy-workflow-gate-producer-test.sh -- registered native gate success must consume the complete actual needs object and satisfy the runtime's shared predicate.
# spec: tests/policy-required-skip-test.sh -- a local aggregate action is executable only after a successful checkout of the same candidate root.
function aggregate_checkout(job,step_index, i,step,command,path,ref,repo,field,ready) {
 for(i=0;i<step_index;i++) {
  step=job_path[job] "/steps/" i;command=value_model[step "/uses"]
  if(command !~ /^actions\/checkout@/ || !step_selected[case_index,job,i])continue
  path=value_model[step "/with/path"]
  if(path!="" && path!=".")continue
  ref=value_model[step "/with/ref"];repo=value_model[step "/with/repository"]
  gsub(/[ \t]/,"",ref);gsub(/[ \t]/,"",repo)
  ready=(command ~ /^actions\/checkout@v[0-9]+([.][0-9]+)*$/ &&
    step_actual_outcomes[case_index,job,i]=="success" &&
    (!((step "/with/ref") in kinds) || ref=="${{github.sha}}") &&
    (!((step "/with/repository") in kinds) || repo=="${{github.repository}}"))
  for(field in kinds)if(index(field,step "/with/")==1 && field !~ /\/(ref|repository|path|fetch-depth|persist-credentials|fetch-tags|token|submodules|lfs)$/)ready=0
 }
 return ready
}
function verify_step_producer(job,step_index,step,declared, path,id,need_object,i,key,result,passing,node) {
 if(trusted_step_producer[job,step_index]=="")return
 if(trusted_step_producer[job,step_index]!="required-gate/v1")fail("unknown registered step producer")
 if(scope=="required-skip-policy")
  gate_verdict("required-gate-local-checkout",case_name,job,aggregate_checkout(job,step_index),"local aggregate action requires a successful checkout of the same candidate root")
 path=step "/with"
 if(kinds[path]!="map" || kinds[path "/needs"]!="scalar" || types_model[path "/needs"]!="string")fail("native gate needs a configured JSON input")
 for(node=0;node<model_count;node++)if(index(model_paths[node],path "/")==1 && model_paths[node]!=path "/needs")fail("unsupported native gate input")
 inspection=1;id=template_value(value_model[path "/needs"]);inspection=0
 if(expression_calls!=1 || expression_operations!=0 || serialized_reference[id]!="needs")fail("native gate input must serialize the actual complete needs object")
 if(scope=="required-gates" || scope=="workflow-contracts" || scope=="required-skip-policy") {
  node=condition_value(step "/continue-on-error","false")
  if(types[node]!="boolean")fail("gate continuation requires a boolean")
  gate_verdict("required-gate-no-tolerance",case_name,job,!truth(node),"aggregate failure cannot be tolerated")
 }
 need_object=required_member(root,"needs","map")
 if(!sizes[need_object])fail("native gate must have dependencies")
 passing=1
 for(i=0;i<sizes[need_object];i++) {
  key=order[need_object,i];result=required_member(members[need_object,key],"result","string")
  if(!required_gate_passes("scalar",types[result],values[result]))passing=0
 }
 if(values[declared]=="success" && !passing)fail("successful result fact contradicts registered native gate predicate")
 print "producer\t" enc(case_name) "\t" enc(job) "\t" step_index "\trequired-gate/v1\t" (passing?"predicate-pass":"predicate-fail") "\tsimulated-predicate-only"
}

# spec: tests/policy-workflow-gate-coverage-test.sh -- dependency completeness is policy, distinct from the helper producer's runtime predicate.
function gate_verdict(rule,case_label,job,passing,reason) {
 print "verdict\t" rule "\t" enc(case_label) "\t" enc(job) "\t" (passing?"pass":"fail") "\t" reason
 if(!passing)policy_fail=1
}
