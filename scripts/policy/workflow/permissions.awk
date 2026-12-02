# platform: host-agnostic
# spec: tests/policy-workflow-permissions-test.sh -- requested job permissions are instantiated per local call, with explicit unknown-default and origin-sensitive OIDC gaps.
BEGIN {FS="\t";registry=ENVIRON["SHIPYARD_PERM_REGISTRY"];manifest=ENVIRON["SHIPYARD_PERM_MANIFEST"];defaults=ENVIRON["SHIPYARD_PERM_DEFAULTS"];bundle=ENVIRON["SHIPYARD_PERM_BUNDLE"];have_defaults=ENVIRON["SHIPYARD_PERM_HAVE_DEFAULTS"]}
function fail(message) {print "workflow-permissions: " message > "/dev/stderr";fatal=1;exit 2}
function decode(s) {gsub(/%09/,"\t",s);gsub(/%0A/,"\n",s);gsub(/%0D/,"\r",s);gsub(/%25/,"%",s);return s}
function enc(s) {gsub(/%/,"%25",s);gsub(/\t/,"%09",s);gsub(/\n/,"%0A",s);gsub(/\r/,"%0D",s);return s}
function label(level) {return level==0?"none":(level==1?"read":(level==2?"write":"unknown"))}
function new_context(parent, id,i,name) {
 id=++context_count
 for(i=0;i<scope_count;i++) {name=scopes[i];permission[id,name]=(parent<0?-1:permission[parent,name]);origin[id,name]=(parent<0?"-":origin[parent,name]);origin_line[id,name]=(parent<0?0:origin_line[parent,name])}
 return id
}
function level(name,value) {
 if(!(name in known))fail("unknown permission scope " name)
 if(value=="none")return 0
 if(value=="read" && can_read[name])return 1
 if(value=="write" && can_write[name])return 2
 fail("unsupported permission level for " name)
}
function reset_context(id,wf,path, i,name) {
 for(i=0;i<scope_count;i++) {name=scopes[i];permission[id,name]=0;origin[id,name]=wf;origin_line[id,name]=lines[wf,path]}
}
function configured(wf,path,parent, id,i,name,p,suffix,mode) {
 id=new_context(parent)
 if(!((wf SUBSEP path) in kind))return id
 reset_context(id,wf,path)
 if(kind[wf,path]=="scalar") {
  if(type[wf,path]!="string" || value[wf,path]!~/^(read-all|write-all)$/)fail("unsupported permissions scalar at " decode(wf) ":" lines[wf,path])
  mode=value[wf,path]
  for(i=0;i<scope_count;i++) {name=scopes[i];permission[id,name]=(mode=="read-all"?(can_read[name]?1:0):(can_write[name]?2:(can_read[name]?1:0)))}
  return id
 }
 if(kind[wf,path]!="map")fail("permissions must be a mapping or a supported all-scopes scalar")
 for(i=0;i<node_count[wf];i++) {
  p=nodes[wf,i];if(index(p,path "/")!=1)continue
  suffix=substr(p,length(path)+2)
  if(index(suffix,"/") || kind[wf,p]!="scalar" || type[wf,p]!="string")fail("permission values must be static string levels")
  permission[id,suffix]=level(suffix,value[wf,p]);origin[id,suffix]=wf;origin_line[id,suffix]=lines[wf,p]
 }
 return id
}
function walk(wf,instance,incoming,depth, root_job,workflow_defaults,i,job,path,requested,j,name,bad,ceiling,target) {
 if(depth>64)fail("local permission graph exceeds supported nesting")
 if(!workflow[wf] || job_count[wf]==0)fail("missing workflow jobs")
 workflow_defaults=configured(wf,"$/permissions",incoming)
 for(i=0;i<job_count[wf];i++) {
  job=jobs[wf,i];path="$/jobs/" job
  requested=configured(wf,path "/permissions",workflow_defaults);bad=0
  for(j=0;j<scope_count;j++) {
   name=scopes[j]
   if(permission[requested,name]<0)fail("default permission context is required for " decode(wf) ":" job)
   ceiling=(depth==0?"-":label(permission[incoming,name]))
   if(depth>0 && permission[incoming,name]<0)fail("caller permission ceiling is unknown")
   if(depth>0 && permission[requested,name]>permission[incoming,name]) {
    if(contract[name]=="oidc")fail("OIDC elevation requires an explicit origin-specific producer contract")
    bad=1;violations=1
   }
   print "permission\t" enc(instance) "\t" wf "\t" job "\t" name "\t" label(permission[requested,name]) "\t" ceiling "\t" origin[requested,name] "\t" origin_line[requested,name]
  }
  print "verdict\t" enc(instance "/" job) "\t" (bad?"fail":"pass") "\t" (depth==0?"requested permissions known":(bad?"callee request exceeds caller ceiling":"callee requests stay within caller ceiling"))
  target=call[wf,job]
  if(target!="") {print "call\t" enc(instance) "\t" job "\t" enc(instance "/" job) "\t" target;walk(target,instance "/" job,requested,depth+1)}
 }
}
FILENAME==registry {
 if($0~/^#/ || NF==0)next
 if(NF!=4 || $1!~/^[a-z][a-z0-9-]*$/ || $2!~/^[01]$/ || $3!~/^[01]$/ || $4!~/^(resource|oidc)$/ || known[$1]++)fail("invalid scope registry")
 scopes[scope_count++]=$1;can_read[$1]=$2+0;can_write[$1]=$3+0;contract[$1]=$4;next
}
FILENAME==manifest {
 if($1=="identity" && $2=="entry")entry=$3
 if($1=="workflow") {workflow[$2]=1;file_workflow[bundle "/" $5]=$2}
 if($1=="call") {if($4!="local")fail("remote workflow requires a trusted producer contract");call[$2,$3]=$5}
 next
}
FILENAME==defaults {
 if($1~/^(map|list|scalar)$/) {default_kind[$2]=$1;default_type[$2]=$3;default_value[$2]=decode($4);default_line[$2]=$NF}
 next
}
{
 wf=file_workflow[FILENAME];if(wf=="")fail("unregistered model file")
 if($1!~/^(map|list|scalar)$/)next
 path=decode($2);kind[wf,path]=$1;type[wf,path]=$3;value[wf,path]=decode($4);lines[wf,path]=$NF;nodes[wf,node_count[wf]++]=path
 n=split(path,parts,"/")
 if((n==2 && tolower(parts[2])=="permissions" && parts[2]!="permissions") || (n==4 && parts[2]=="jobs" && tolower(parts[4])=="permissions" && parts[4]!="permissions"))fail("unsupported permission keyword case")
 if(n==3 && parts[2]=="jobs") {
  if($1!="map" || parts[3]!~/^[A-Za-z_][A-Za-z_0-9-]*$/)fail("invalid job identity or shape")
  jobs[wf,job_count[wf]++]=parts[3]
 }
}
END {
 if(fatal)exit 2
 if(scope_count==0 || !workflow[entry])fail("incomplete permission graph inputs")
 base=new_context(-1)
 if(have_defaults==1) {
  if(default_kind["$"]!="map")fail("default context must be a permissions map")
  for(i=0;i<scope_count;i++) {name=scopes[i];permission[base,name]=0;origin[base,name]="defaults";origin_line[base,name]=default_line["$"]}
  for(path in default_kind)if(path!="$") {
   if(path!~/^\$\/[^\/]+$/ || default_kind[path]!="scalar" || default_type[path]!="string")fail("invalid default permission context")
   name=substr(path,3);permission[base,name]=level(name,default_value[path]);origin_line[base,name]=default_line[path]
  }
 }
 walk(entry,"root",base,0)
 exit violations?1:0
}
