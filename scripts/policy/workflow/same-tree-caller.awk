# platform: host-agnostic
# spec: tests/policy-same-tree-caller-test.sh -- verify the reuse producer, guarded build edges and exact API job names from tracked workflow roles.
function finding(message) {print "fail\t" enc(message);violations=1}
function compact(text) {gsub(/[ \t\r\n]/,"",text);return text}
function scalar(wf,path) {return kind[wf,path]=="scalar" && type[wf,path]=="string"}
function mandatory(wf,path, condition,soft) {
 condition=path "/if";soft=path "/continue-on-error"
 return (!((wf SUBSEP condition) in kind) || compact(value[wf,condition])~/^(success\(\)|[$][{][{]success\(\)[}][}])$/) &&
        (!((wf SUBSEP soft) in kind) || (type[wf,soft]=="boolean" && value[wf,soft]=="false"))
}
function caller_source_checkout(wf,path, reference,repository,destination,field,parts) {
 reference=path "/with/ref";repository=path "/with/repository";destination=path "/with/path"
 if(!mandatory(wf,path) ||
    ((wf SUBSEP reference) in kind && compact(value[wf,reference])!="${{github.sha}}") ||
    ((wf SUBSEP repository) in kind && compact(value[wf,repository])!="${{github.repository}}") ||
    ((wf SUBSEP destination) in kind && value[wf,destination]!="."))return 0
 for(field in kind) {
  split(field,parts,SUBSEP)
  if(parts[1]==wf && index(parts[2],path "/with/")==1 && parts[2]!~/\/(ref|repository|path|fetch-depth|persist-credentials|fetch-tags|token|submodules|lfs)$/)return 0
 }
 return 1
}
function inspect_producer(wf,job,idx, path,step,i,checkout,install,decision,publisher,id,raw,n,lines,permission,target) {
 path="$/jobs/" job;step=path "/steps/" idx;id=value[wf,step "/id"]
 if(kind[wf,path "/strategy"]!="" || !mandatory(wf,path) || !mandatory(wf,step))finding("the reuse producer must run once without tolerating failure")
 if(id!~/^[A-Za-z_][A-Za-z0-9_-]*$/ || compact(value[wf,path "/outputs/reuse"])!="${{steps." id ".outputs.reuse}}")
  finding("the version job must export the actual reuse step result")
 permission=(kind[wf,path "/permissions"]!=""?path "/permissions":"$/permissions")
 if(value[wf,permission "/actions"]!="read" && value[wf,permission]!="read-all")finding("the version job needs actions read permission")
 for(i=0;i<idx;i++) {
  target=path "/steps/" i
  if(value[wf,target "/uses"]~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ &&
     (value[wf,target "/with/path"]=="" || value[wf,target "/with/path"]==".")) {
   checkout=caller_source_checkout(wf,target);install=decision=0
  }
  if(checkout && tolower(value[wf,target "/uses"])~/^mavergreen\/shipyard\/[.]github\/actions\/install@v1([.][0-9]+[.][0-9]+)?$/ && mandatory(wf,target)) {install=1;decision=0}
  publisher=value[wf,target "/id"]
  if(install && operation[wf,job,i]=="version" && publisher~/^[A-Za-z_][A-Za-z0-9_-]*$/ && mandatory(wf,target) &&
     compact(value[wf,step "/with/publish"])=="${{steps." publisher ".outputs.publish}}")decision=1
 }
 if(!checkout || !install || !decision)finding("checkout and install must precede the raw publish decision passed to the reuse action")
 raw=value[wf,step "/with/require-jobs"]
 if(!scalar(wf,step "/with/require-jobs") || index(raw,"${{"))fail("required job names need an authored literal list")
 n=split(raw,lines,"\n")
 for(i=1;i<=n;i++)if(lines[i]!="") {
  if(lines[i]~/[\r\t]/ || lines[i]~/^ | $/ || requested[lines[i]]++)finding("ambiguous required job name")
 }
}
function guards(lo,hi,depth, i,level,start,pieces,any_and) {
 if(depth>64)fail("reuse condition nesting exceeds supported limit")
 while(word[lo]=="(" && close_at[lo]==hi) {lo++;hi--}
 level=0;start=lo
 for(i=lo;i<=hi;i++) {
  if(word[i]=="(" || word[i]=="[")level++
  if(word[i]==")" || word[i]=="]")level--
  if(!level && word[i]=="||")return 0
  if(!level && word[i]=="&&")any_and=1
 }
 if(any_and) {
  level=0
  for(i=lo;i<=hi;i++) {
   if(word[i]=="(" || word[i]=="[")level++
   if(word[i]==")" || word[i]=="]")level--
   if(!level && word[i]=="&&") {if(guards(start,i-1,depth+1))return 1;start=i+1}
  }
  return guards(start,hi,depth+1)
 }
 pieces="";for(i=lo;i<=hi;i++)pieces=pieces word[i] " "
 return pieces=="needs . " tolower(producer_job) " . outputs . reuse == empty-string " ||
        pieces=="empty-string == needs . " tolower(producer_job) " . outputs . reuse "
}
function guarded(job, path,needs,i,text,n,level,stack) {
 path="$/jobs/" job;needs=path "/needs"
 if(value[entry,needs]!=producer_job) {
  for(i=0;(entry SUBSEP needs "/" i) in kind;i++)if(value[entry,needs "/" i]==producer_job)break
  if(!((entry SUBSEP needs "/" i) in kind))return 0
 }
 text=value[entry,path "/if"];if(text=="")return 0
 inspection=1;evaluate_expression(text);inspection=0
 sub(/^[ \t\r\n]+/,"",text);sub(/[ \t\r\n]+$/,"",text)
 if(substr(text,1,3)=="${{")text=substr(text,4,length(text)-5)
 expression=text;position=1;n=0;level=0
 for(i in close_at)delete close_at[i]
 token()
 while(lexeme!="end") {
  word[++n]=(lexeme=="identifier"?tolower(lexvalue):lexeme=="literal" && types[lexvalue]=="string" && values[lexvalue]==""?"empty-string":lexeme)
  if(lexeme=="(")stack[++level]=n
  if(lexeme==")")close_at[stack[level--]]=n
  token()
 }
 return guards(1,n,0)
}
function add_job_names(wf,job,prefix,wants_build, path,i,label,name,loc) {
 path="$/jobs/" job;label=value[wf,path "/name"]
 if(label=="")label=job
 matrix_source_begin(path "/strategy/matrix");root=make("map","")
 for(i=0;i<node_count[wf];i++) {loc=nodes[wf,i];matrix_source_add(kind[wf,loc],loc,type[wf,loc],value[wf,loc])}
 if(matrix_definition) {
  if(index(label,"${{")==0)fail("matrix needs explicit API job names from its authored name expression")
  matrix_expand(matrix_definition)
 } else {matrix_tuple_count=1;matrix_tuple[0]=make("map","")}
 for(i=0;i<matrix_tuple_count;i++) {
  root=make("map","");put(root,"matrix",matrix_tuple[i]);name=prefix values[render_template(label)]
  if(name=="" || name~/[\t\r\n]/ || names[name]++)fail("API job names are ambiguous")
  if(wants_build) {required[name]=1;build_count++}
 }
}
function inspect_jobs(wf,prefix,boundary,depth, i,j,path,target,root_job,name) {
 if(depth>64 || active[wf]++)fail("reusable workflow closure contains a cycle")
 for(i=0;i<job_count[wf];i++) {
  j=jobs[wf,i];path="$/jobs/" j;root_job=(boundary==""?j:boundary);target=reusable_target[wf,j]
  if(target!="") {
   name=value[wf,path "/name"];if(name=="")name=j
   if(index(name,"${{") || kind[wf,path "/strategy"]!="")fail("a reusable caller needs a literal nonmatrix job name")
   inspect_jobs(target,prefix name " / ",root_job,depth+1)
  } else {
   add_job_names(wf,j,prefix,build[wf,j])
   if(build[wf,j] && !checked_boundary[root_job]++ && !guarded(root_job))finding("build job " root_job " lacks the version result as a required reuse guard")
  }
 }
 active[wf]--
}
FILENAME==manifest {
 if($1=="identity" && $2=="entry")entry=$3
 if($1=="workflow")model_workflow[bundle "/" $5]=$2
 if($1=="call") {if($4!="local")fail("same-tree needs the complete local workflow closure");reusable_target[$2,$3]=$5}
 next
}
FILENAME==bindings {
 if($1=="classification") {
  operation[$2,$3,$4]=$5
  if($5=="build")build[$2,$3]=1
 }
 next
}
$1~/^(map|list|scalar)$/ {
 wf=model_workflow[FILENAME];if(wf=="")fail("unregistered workflow model")
 node=decode($2);kind[wf,node]=$1;type[wf,node]=$3;value[wf,node]=decode($4);nodes[wf,node_count[wf]++]=node
 if(node~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*$/) {split(node,p,"/");jobs[wf,job_count[wf]++]=p[3]}
 if(node~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/steps\/[0-9]+\/uses$/ &&
    tolower(value[wf,node])~/^mavergreen\/shipyard\/[.]github\/actions\/same-tree@v1([.][0-9]+[.][0-9]+)?$/) {
  split(node,p,"/");producers++;producer_job=p[3];producer_step=p[5];producer_workflow=wf
 }
}
END {
 if(failed)exit 2
 if(producers!=1 || producer_workflow!=entry || operation[entry,producer_job,producer_step]!="reuse") {
  finding("the entry must have one reviewed shared same-tree producer");exit 1
 }
 inspect_producer(entry,producer_job,producer_step)
 inspect_jobs(entry,"","",0)
 if(!build_count)fail("reviewed workflow closure declares no build jobs")
 for(name in required)if(!requested[name])finding("the reuse gate omits exact build job " name)
 for(name in requested)if(!names[name])finding("the reuse gate names no job " name)
 if(!violations)print "pass\tthe source-bound reuse result guards each reviewed build and requires its exact earlier-run job name"
 exit violations?1:0
}
