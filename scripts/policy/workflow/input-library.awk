# platform: host-agnostic
# spec: tests/policy-workflow-inputs-test.sh and tests/policy-workflow-graph-test.sh -- one callable input signature and binding authority.
function identifier(s) {return s~/^[A-Za-z_][A-Za-z_0-9-]*$/}
function verdict(caller,job,input,status,message,instance) {print "verdict\t" caller "\t" job "\t" input "\t" status "\t" enc(message) "\t" enc(instance);if(status=="fail")violations=1}
function signature(wf, base,i,path,name,rest,t,required,default_path,parts,n) {
 base="$/on/workflow_call/inputs"
 if(!((wf SUBSEP base) in kind))return
 if(kind[wf,base]!="map")fail("callee inputs must be a mapping")
 for(i=0;i<node_count[wf];i++) {
  path=nodes[wf,i]
  if(index(path,base "/")!=1)continue
  rest=substr(path,length(base)+2)
  if(index(rest,"/")) {
   n=split(rest,parts,"/")
   if(n!=2 || parts[2]!~/^(type|required|default|description)$/ || kind[wf,path]!="scalar")fail("unknown or unsupported input declaration field")
   if(parts[2]=="description" && type[wf,path]!="string")fail("input description must be a string")
   continue
  }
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
function bind_input_args(from,to,j,context,instance,shape_only, base,i,path,rest,name,n,bad,arguments,binding,id,t,provided) {
 root=context;base="$/jobs/" j "/with";bad=0;arguments=make("map","")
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
    if(type[from,path]=="string" && index(value[from,path],"${{")) {if(shape_only) {provided[name]=1;continue};id=template_value(value[from,path]);binding="expression"}
    else id=make(type[from,path],value[from,path])
    require_available(id);put(arguments,name,id);provided[name]=1
    if(types[id]!=declared[to,name]) {verdict(from,j,name,"fail","argument does not match declared input type",instance);bad=1}
    else if(!shape_only) {print "input\t" from "\t" j "\t" to "\t" name "\t" declared[to,name] "\t" binding "\t" enc(instance);verdict(from,j,name,"pass","argument matches declared type",instance)}
   }
  }
  for(i=0;i<input_count[to];i++) {
   name=input_order[to,i];if(provided[name])continue
   if(is_required[to,name]) {verdict(from,j,name,"fail","required input is absent",instance);bad=1;continue}
   t=declared[to,name];path="$/on/workflow_call/inputs/" name "/default"
   id=make(t,has_default[to,name]?value[to,path]:(t=="boolean"?"false":(t=="number"?"0":"")));require_available(id);put(arguments,name,id);provided[name]=1
   if(!shape_only)print "input\t" from "\t" j "\t" to "\t" name "\t" t "\t" (has_default[to,name]?"declared-default":"implicit-default") "\t" enc(instance)
   if(!shape_only)verdict(from,j,name,"pass","optional input has a typed default",instance)
  }
 return bad?0:arguments
}

# spec: tests/policy-workflow-secret-bindings-test.sh -- validate binding shape, never resolve credential values.
function secret_signature(wf, base,i,path,rest,name,parts,n,required) {
 base="$/on/workflow_call/secrets"
 if(!((wf SUBSEP base) in kind))return
 if(kind[wf,base]!="map")fail("callee secrets must be a mapping")
 for(i=0;i<node_count[wf];i++) {
  path=nodes[wf,i];if(index(path,base "/")!=1)continue
  rest=substr(path,length(base)+2)
  if(index(rest,"/")) {
   n=split(rest,parts,"/")
   if(n!=2 || parts[2]!~/^(required|description)$/ || kind[wf,path]!="scalar")fail("unsupported secret declaration field")
   if(parts[2]=="description" && type[wf,path]!="string")fail("secret description must be a string")
   continue
  }
  name=rest
  if(!identifier(name) || kind[wf,path]!="map" || secret_folded[wf,tolower(name)]++)fail("unsupported or colliding secret identity")
  secret_declared[wf,name]=1;secret_order[wf,secret_count[wf]++]=name
  required=path "/required"
  if((wf SUBSEP required) in kind) {
   if(type[wf,required]!="boolean")fail("secret required must be a boolean")
   secret_required[wf,name]=(value[wf,required]=="true")
  }
 }
}
function validate_secret_bindings(from,to,j,instance, base,i,path,name,n,provided) {
 base="$/jobs/" j "/secrets"
 if((from SUBSEP base) in kind) {
  if(kind[from,base]=="scalar" && type[from,base]=="string" && value[from,base]=="inherit") {
   print "secret-binding\t" from "\t" j "\t" to "\tinherit\tavailability-unproven\t" enc(instance)
   return
  }
  if(kind[from,base]!="map")fail("caller secrets must be a named mapping or inherit")
  for(i=0;i<node_count[from];i++) {
   path=nodes[from,i];if(index(path,base "/")!=1)continue
   name=substr(path,length(base)+2)
   if(!identifier(name) || kind[from,path]!="scalar" || type[from,path]!="string")fail("secret bindings must be named scalar strings")
   if(!secret_declared[to,name]) {
    for(n=0;n<secret_count[to];n++)if(tolower(secret_order[to,n])==tolower(name))fail("secret name case requires an explicit adapter")
    verdict(from,j,name,"fail","caller supplies an undeclared secret",instance)
   }else {
    provided[name]=1
    print "secret-binding\t" from "\t" j "\t" to "\t" name "\tavailability-unproven\t" enc(instance)
   }
  }
 }
 for(i=0;i<secret_count[to];i++) {
  name=secret_order[to,i]
  if(secret_required[to,name] && !provided[name])verdict(from,j,name,"fail","required secret binding is absent",instance)
 }
}
