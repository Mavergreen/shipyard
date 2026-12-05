# platform: host-agnostic
# spec: tests/policy-build-transition-test.sh -- canonicalize one artifact-producing workflow role across an immutable host transition.
BEGIN { FS=OFS="\t" }
function decode_transition(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function trim_transition(text) {sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text);return text}
function fail_transition(message) {print message > "/dev/stderr";exit 1}
function block_transition(message) {print message > "/dev/stderr";exit 2}
function transition_required(node, condition) {
 condition=value[node "/if"];gsub(/[ \t]/,"",condition)
 return (!((node "/if") in shape) || condition~/^(true|success\(\)|[$][{][{](true|success\(\))[}][}])$/) &&
  (!((node "/continue-on-error") in shape) || (type[node "/continue-on-error"]=="boolean" && value[node "/continue-on-error"]=="false"))
}
function related_checkout(step, option,ref,repository) {
 if(!transition_required(step) || value[step "/with/path"]!~/^[.]?$/)return 0
 ref=value[step "/with/ref"];gsub(/[ \t]/,"",ref)
 repository=value[step "/with/repository"];gsub(/[ \t]/,"",repository)
 if((step "/with/ref" in shape) && ref!="${{github.sha}}")return 0
 if((step "/with/repository" in shape) && repository!="${{github.repository}}")return 0
 for(option in shape)if(index(option,step "/with/")==1 && option!~/\/(repository|ref|path|fetch-depth|fetch-tags|persist-credentials|token|submodules|lfs)$/)return 0
 return 1
}
function transition_fields(prefix,section, path,relative,i,j,n,list) {
 for(path in shape)if(index(path,prefix "/")==1) {
  relative=substr(path,length(prefix)+2)
  if(section=="global" && relative!~/^(env|defaults|permissions)(\/|$)/)continue
  if(section=="job" && relative~/^(name|runs-on|timeout-minutes|steps|strategy)(\/|$)/)continue
  if(section=="step" && relative=="name")continue
  j=++n
  while(j>1 && list[j-1]>relative){list[j]=list[j-1];j--}
  list[j]=relative
 }
 for(i=1;i<=n;i++) {
  relative=list[i];path=prefix "/" relative
  printf "field\t%s\t%s\t%s\n",relative,(shape[path]=="scalar"?type[path]:shape[path]),encoded[path]
 }
}
function plain_run(step, item) {
 for(item in shape)if(index(item,step "/")==1 && item!=step "/run" && item!=step "/name")return 0
 return 1
}
function shared_recipe(step,source, source_lines,lines,i,text,command_lines,j,n,kind,argument,parts,expected,
                      candidate,events,command_text) {
 lines=split(source,source_lines,"\n")
 for(i=1;i<=lines;i++) {
  text=trim_transition(source_lines[i]);if(text=="" || substr(text,1,1)=="#")continue
  n=split(text,command_lines,/&&/)
  for(j=1;j<=n;j++) {
   command_text=trim_transition(command_lines[j]);events++
   if(command_text~/^shipyard-cmake[ \t]+--preset[ \t]+[A-Za-z0-9_.-]+$/)kind="configure"
   else if(command_text~/^shipyard-cmake[ \t]+--build[ \t]+--preset[ \t]+[A-Za-z0-9_.-]+$/)kind="build"
   else if(command_text~/^shipyard-ctest[ \t]+--preset[ \t]+[A-Za-z0-9_.-]+$/)kind="test"
   else continue
   candidate++
   argument=split(command_text,parts,/[ \t]+/)
   recipe_kind[candidate]=kind;recipe_preset[candidate]=parts[argument]
  }
 }
 if(!candidate)return 0
 if(candidate!=events || !plain_run(step))block_transition("the shared recipe has other operations or step controls that need separate review")
 if(!installed)fail_transition("the shared build recipe must follow the shared installer")
 for(i=1;i<=candidate;i++) {
  expected=(phase==0?"configure":phase==1?"build":phase==2?"test":"")
  if(recipe_kind[i]!=expected)fail_transition("configure, build and test must occur in order")
  if(phase && preset!=recipe_preset[i])fail_transition("configure, build and test must use the same preset")
  preset=recipe_preset[i];phase++
  print "recipe",expected,preset
 }
 return 1
}
function direct_dependency(job,target, i) {
 if(shape[job "/needs"]=="scalar")return value[job "/needs"]==target
 for(i=0;((job "/needs/" i) in shape);i++)if(value[job "/needs/" i]==target)return 1
 return 0
}
function artifact_consumer( i,job,j,step,consume) {
 for(i=1;i<=job_count;i++) {
  job=jobs[i]
  if(!direct_dependency(job,job_id) || !transition_required(job))continue
  for(j=0;((step=job "/steps/" j) in shape);j++) {
   if(tolower(value[step "/uses"])!~/^actions\/download-artifact@v[0-9]+([.][0-9]+)*$/ ||
      value[step "/with/name"]!=artifact || !transition_required(step))continue
   consume++
   print "consumer",substr(job,8)
   transition_fields(step,"step")
  }
 }
 if(consume!=1)fail_transition("the selected role needs one required artifact consumer of " artifact)
}
$1~/^(map|list|scalar)$/ {
 path=decode_transition($2);shape[path]=$1;type[path]=$3;value[path]=decode_transition($4);encoded[path]=$4
 if(path~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*$/)jobs[++job_count]=path
}
END {
 job="$/jobs/" job_id
 runner=tolower(value[job "/runs-on"])
 if(shape[job "/steps"]!="list" || (host=="mac" && runner!~/^(macos|xcode)-[a-z0-9.-]+$/) ||
    (host=="linux" && runner!~/^ubuntu-[a-z0-9.-]+$/) || (job "/strategy" in shape) || !transition_required(job))
  fail_transition("the selected role must be required on the expected literal runner family")
 if(value["$/defaults/run/shell"]!~/^(sh|bash)?$/ || value[job "/defaults/run/shell"]!~/^(sh|bash)?$/)
  block_transition("the shared recipe needs standard shell failure behavior to compare split steps")
 print "global"
 transition_fields("$","global")
 print "job",job_id
 transition_fields(job,"job")
 for(i=0;((step=job "/steps/" i) in shape);i++) {
  use=tolower(value[step "/uses"]);run=value[step "/run"]
  if(use~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ && value[step "/with/path"]~/^[.]?$/) {
   if(checkout || installed || !related_checkout(step))fail_transition("the selected role needs one required same-repository checkout")
   checkout=1
  }
  if(use~/^mavergreen\/shipyard\/\.github\/actions\/install@v1([.][0-9]+[.][0-9]+)?$/) {
   if(!checkout || installed || !transition_required(step))fail_transition("the selected role needs one required shared installation after checkout")
   installed=1
  }
  if(use~/^actions\/upload-artifact@v[0-9]+([.][0-9]+)*$/ && value[step "/with/name"]==artifact) {
   if(phase!=3 || !transition_required(step) || value[step "/with/path"]=="")fail_transition("the required artifact upload must follow the shared build and tests")
   uploads++
  }
  # spec: Mavergreen/gh 21766a5 and f15fe7e9 -- the Mac diagnostic reported versions without configuring or building anything.
  if(host=="mac" && plain_run(step) && run~/^clang --version\nxcodebuild -version\n?$/)continue
  if(type[step "/run"]=="string" && shared_recipe(step,run))continue
  print "step"
  transition_fields(step,"step")
 }
 if(!installed || phase!=3 || uploads!=1)fail_transition("the selected role must install, configure, build, test and upload its named artifact")
 artifact_consumer()
}
