# platform: host-agnostic
# spec: tests/policy-workflow-gate-producer-test.sh -- registered native gate success must consume the complete actual needs object and satisfy the runtime's shared predicate.
function verify_step_producer(job,step_index,step,declared, path,id,need_object,i,key,result,passing,node) {
 if(trusted_step_producer[job,step_index]=="")return
 if(trusted_step_producer[job,step_index]!="required-gate/v1")fail("unknown registered step producer")
 path=step "/with"
 if(kinds[path]!="map" || kinds[path "/needs"]!="scalar" || types_model[path "/needs"]!="string")fail("native gate needs a configured JSON input")
 for(node=0;node<model_count;node++)if(index(model_paths[node],path "/")==1 && model_paths[node]!=path "/needs")fail("unsupported native gate input")
 inspection=1;id=template_value(value_model[path "/needs"]);inspection=0
 if(expression_calls!=1 || expression_operations!=0 || serialized_reference[id]!="needs")fail("native gate input must serialize the actual complete needs object")
 if(scope=="required-gates" || scope=="workflow-contracts") {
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
