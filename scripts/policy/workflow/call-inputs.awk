# platform: host-agnostic
# spec: tests/policy-workflow-inputs-test.sh -- source-bound local signatures and recursive typed input bindings; unavailable external producers block.
BEGIN {call_count=0;FS="\t";manifest=ENVIRON["SHIPYARD_INPUT_MANIFEST"];bundle=ENVIRON["SHIPYARD_INPUT_BUNDLE"]}
function identifier(s) {return s~/^[A-Za-z_][A-Za-z_0-9-]*$/}
function verdict(caller,job,input,status,message,instance) {print "verdict\t" caller "\t" job "\t" input "\t" status "\t" enc(message) "\t" enc(instance);if(status=="fail")violations=1}
function signature(wf, base,i,path,name,rest,t,required,default_path) {
 base="$/on/workflow_call/inputs"
 if(!((wf SUBSEP base) in kind))return
 if(kind[wf,base]!="map")fail("callee inputs must be a mapping")
 for(i=0;i<node_count[wf];i++) {
  path=nodes[wf,i]
  if(index(path,base "/")!=1)continue
  rest=substr(path,length(base)+2);if(index(rest,"/"))continue
  name=rest
  if(!identifier(name) || kind[wf,path]!="map" || signature_names[wf,tolower(name)]++)fail("unsupported or colliding input identity")
  t=value[wf,path "/type"]
  if(type[wf,path "/type"]!="string" || t!~/^(string|boolean|number)$/)fail("input requires a supported declared type")
  declared[wf,name]=t;input_order[wf,input_count[wf]++]=name
  required=path "/required"
  if((wf SUBSEP required) in kind) {
   if(type[wf,required]!="boolean")fail("required must be a boolean")
   is_required[wf,name]=(value[wf,required]=="true")
  }
  default_path=path "/default"
  if((wf SUBSEP default_path) in kind) {
   if(kind[wf,default_path]!="scalar" || type[wf,default_path]!=t || (t=="string" && index(value[wf,default_path],"${{")))fail("default must be a literal of the declared type")
   has_default[wf,name]=1
  }
 }
}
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
function expression_value(text, input_object, result) {
 expression=text
 sub(/^[ \r\n\t]+/,"",expression);sub(/[ \r\n\t]+$/,"",expression)
 if(substr(expression,1,3)!="${{" || substr(expression,length(expression)-1)!="}}")fail("mixed expression template requires an explicit adapter")
 expression=substr(expression,4,length(expression)-5)
 root=make("map","");if(input_object)put(root,"inputs",input_object)
 position=1;has_status=0;token();result=logical_or(0);if(lexeme!="end")fail("trailing input expression tokens")
 return result
}
function walk(from,instance,input_object,depth, c,to,j,base,i,path,rest,name,n,bad,arguments,binding,id,t,key) {
 if(depth>64)fail("input graph nesting exceeds limit")
 for(c=0;c<call_count;c++) {
  if(caller[c]!=from)continue
  to=callee[c];j=job[c];base="$/jobs/" j "/with";bad=0;arguments=make("map","")
  if((from SUBSEP base) in kind) {
   if(kind[from,base]!="map")fail("caller with must be a mapping")
   for(i=0;i<node_count[from];i++) {
    path=nodes[from,i];if(index(path,base "/")!=1)continue
    rest=substr(path,length(base)+2);if(index(rest,"/"))fail("input arguments must be scalar values")
    name=rest;if(!identifier(name))fail("unsupported caller input identity")
    if(!((to SUBSEP name) in declared)) {
     for(n=0;n<input_count[to];n++)if(tolower(input_order[to,n])==tolower(name))fail("input name case requires an explicit adapter")
     verdict(from,j,name,"fail","caller supplies an undeclared input",instance);bad=1;continue
    }
    if(kind[from,path]!="scalar")fail("input arguments must be scalar values")
    binding="provided"
    if(type[from,path]=="string" && index(value[from,path],"${{")) {id=expression_value(value[from,path],input_object);binding="expression"}
    else id=make(type[from,path],value[from,path])
    put(arguments,name,id)
    if(types[id]!=declared[to,name]) {verdict(from,j,name,"fail","argument does not match declared input type",instance);bad=1}
    else {print "input\t" from "\t" j "\t" to "\t" name "\t" declared[to,name] "\t" binding "\t" enc(instance);verdict(from,j,name,"pass","argument matches declared type",instance)}
   }
  }
  for(i=0;i<input_count[to];i++) {
   name=input_order[to,i];if((arguments SUBSEP fold(name)) in members)continue
   if(is_required[to,name]) {verdict(from,j,name,"fail","required input is absent",instance);bad=1;continue}
   t=declared[to,name];path="$/on/workflow_call/inputs/" name "/default"
   id=make(t,has_default[to,name]?value[to,path]:(t=="boolean"?"false":(t=="number"?"0":"")));put(arguments,name,id)
   print "input\t" from "\t" j "\t" to "\t" name "\t" t "\t" (has_default[to,name]?"declared-default":"implicit-default") "\t" enc(instance)
   verdict(from,j,name,"pass","optional input has a typed default",instance)
  }
  print "call\t" from "\t" j "\t" to "\t" enc(instance "/" j)
  if(!bad)walk(to,instance "/" j,arguments,depth+1)
 }
}
END {
 if(failed)exit 2
 for(wf in workflow)signature(wf)
 if(!workflow[entry])fail("missing entry workflow")
 walk(entry,"root",0,0)
 if(!call_count)print "verdict\t-\t-\t-\tnot-applicable\tno local reusable calls"
 exit violations?1:0
}
