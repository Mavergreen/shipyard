# platform: host-agnostic
# spec: tests/policy-workflow-inputs-test.sh -- source-bound local signatures and recursive typed input bindings; unavailable external producers block.
BEGIN {call_count=0;FS="\t";manifest=ENVIRON["SHIPYARD_INPUT_MANIFEST"];bundle=ENVIRON["SHIPYARD_INPUT_BUNDLE"]}
FILENAME==manifest {
 if($1=="identity" && $2=="entry")entry=$3
 if($1=="workflow") {workflow[$2]=1;file_workflow[bundle "/" $5]=$2}
 if($1=="call") {if($4!="local")fail("remote producer input contract unavailable");caller[call_count]=$2;job[call_count]=$3;callee[call_count++]=$5}
 next
}
{
 wf=file_workflow[FILENAME];if(wf=="")fail("unregistered source model")
 if($1~/^(map|list|scalar)$/) {path=decode($2);kind[wf,path]=$1;type[wf,path]=$3;value[wf,path]=decode($4);nodes[wf,node_count[wf]++]=path}
}
function walk(from,instance,input_object,depth, c,to,j,arguments,context) {
 if(depth>64)fail("input graph nesting exceeds limit")
 context=make("map","");if(input_object)put(context,"inputs",input_object)
 for(c=0;c<call_count;c++) {
  if(caller[c]!=from)continue
  to=callee[c];j=job[c];arguments=bind_input_args(from,to,j,context,instance,0);validate_secret_bindings(from,to,j,instance)
  print "call\t" from "\t" j "\t" to "\t" enc(instance "/" j)
  if(arguments)walk(to,instance "/" j,arguments,depth+1)
 }
}
END {
 if(failed)exit 2
 for(wf in workflow) {signature(wf);secret_signature(wf)}
 if(!workflow[entry])fail("missing entry workflow")
 walk(entry,"root",0,0)
 if(!call_count)print "verdict\t-\t-\t-\tnot-applicable\tno local reusable calls"
 exit violations?1:0
}
