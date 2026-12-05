# platform: host-agnostic
# spec: tests/policy-darwin-guest-test.sh -- identify explicit required guest commands and bind them to a configured Mavericks VM route.
BEGIN {FS="\t"}
function guest_decode(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function emit_required_suites(frame, head,first,i,operand) {
 head=command[frame];first=1
 if(head~/^(sh|bash|\/bin\/sh|\/bin\/bash)$/) {
  while(argument[frame,first]~/^(-e|-u|-eu|--)$/)first++
  head=argument[frame,first++]
 }
 if(head!~/(^|\/)run-repo-tests[.]sh$/ || argument[frame,first]!="--required-guest")return
 if(head!~/^([$]SHIPYARD_SCRIPTS|[$][{]SHIPYARD_SCRIPTS[}]|([.]\/)?[.]shipyard\/scripts)\/run-repo-tests[.]sh$/ &&
    !(self && head~/^([.]\/)?scripts\/run-repo-tests[.]sh$/)) {
  print "unbound-runner\t-";return
 }
 if(argc[frame]<=first) {print "unknown-suite\t-";return}
 for(i=first+1;i<=argc[frame];i++) {
  operand=argument[frame,i]
  if(operand~/^tests\/[A-Za-z0-9_][A-Za-z0-9_.-]*[.]sh$/)print "suite\t" operand
  else print "unknown-suite\t-"
 }
}
function compact_guest(text) {gsub(/[ \t]/,"",text);return text}
function disabled_guest(path) {
 return compact_guest(value[path "/if"])~/^(false|[$][{][{]false[}][}])$/
}
function mandatory_guest(path) {
 return !((path "/continue-on-error") in shape) ||
  (type[path "/continue-on-error"]=="boolean" && value[path "/continue-on-error"]=="false")
}
function setup_required(path) {
 return mandatory_guest(path) && (!((path "/if") in shape) ||
  compact_guest(value[path "/if"])~/^(true|success\(\)|[$][{][{](true|success\(\))[}][}])$/)
}
function canonical_guest_action(step,use) {
 return use~/^mavergreen\/mavericks-vm@v1([.][0-9]+[.][0-9]+)?$/ &&
  (!((step "/with/release") in shape) || value[step "/with/release"]=="10.9") &&
  (!((step "/with/osname") in shape) || value[step "/with/osname"]=="mavericks") &&
  (!((step "/with/arch") in shape) || value[step "/with/arch"]=="x86_64") &&
  (!((step "/with/sync") in shape) || value[step "/with/sync"]~/^(rsync|scp|tar)$/)
}
function guest_checkout(step, option) {
 if(!setup_required(step) ||
    ((step "/with/ref") in shape && compact_guest(value[step "/with/ref"])!="${{github.sha}}") ||
    ((step "/with/repository") in shape && compact_guest(value[step "/with/repository"])!="${{github.repository}}"))return 0
 for(option in shape)if(index(option,step "/with/")==1 && option!~/\/(repository|ref|path|fetch-depth|fetch-tags|persist-credentials|token|submodules|lfs)$/)return 0
 return 1
}
function guest_body(scope,job,step,index_step,body) {
 if(type[body]!="string")return
 if(!mandatory_guest(job) || !mandatory_guest(step))scope="optional"
 print scope "\t" substr(job,8) "\t" index_step "\t" encoded[body]
}
function guest_sites(job, i,step,use,shell,slot,scope,cache,vm,checkout) {
 if(disabled_guest(job))return
 for(i=0;((step=job "/steps/" i) in shape);i++) {
  if(disabled_guest(step))continue
  use=tolower(value[step "/uses"])
  if(use~/^actions\/checkout@/ && value[step "/with/path"]~/^[.]?$/)
   checkout=use~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ && guest_checkout(step)
  if(use~/^mavergreen\/mavericks-vm@/) {
   vm=checkout && canonical_guest_action(step,use)
   scope=vm?"guest":"unknown-vm"
   guest_body(scope,job,step,i,step "/with/run")
   cache=value[step "/with/cache-after-prepare"]
   if(vm && ((step "/with/cache-after-prepare") in shape) && cache!="false")scope=(cache=="true"?"cached":"unknown-vm")
   guest_body(scope,job,step,i,step "/with/prepare")
   shell=value[step "/with/custom-shell-name"]
   if(!((step "/with/custom-shell-name") in shape))shell="mavericks"
   if(shell~/^[A-Za-z][A-Za-z0-9_-]*$/)ready[job,shell]=vm && setup_required(step)
  }
  slot=step "/shell"
  if(!(slot in shape))slot=job "/defaults/run/shell"
  if(!(slot in shape))slot="$/defaults/run/shell"
  shell=value[slot]
  if(index(shell,"${{"))scope="unknown-shell"
  else if(sub(/[ \t]+[{]0[}]$/,"",shell) && ready[job,shell])scope="guest"
  else scope="host"
  guest_body(scope,job,step,i,step "/run")
 }
}
mode=="argv" {
 if($1=="start" && NF==4)command[$2]=guest_decode($4)
 else if($1=="arg" && NF==3 && ($2 in command))argument[$2,++argc[$2]]=guest_decode($3)
 else if($1=="end" && NF==2 && ($2 in command)) {
  emit_required_suites($2)
  for(i=1;i<=argc[$2];i++)delete argument[$2,i]
  delete command[$2];delete argc[$2]
 } else if($1!="write")bad=1
 next
}
$1~/^(map|list|scalar)$/ {
 path=guest_decode($2);shape[path]=$1;type[path]=$3;value[path]=guest_decode($4);encoded[path]=$4
 if(path~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*$/)jobs[++job_count]=path
}
END {
 if(mode=="argv") {
  for(open_command in command)bad=1
  exit bad?2:0
 }
 if(shape["$/jobs"]!="map")exit 2
 for(job_index=1;job_index<=job_count;job_index++)guest_sites(jobs[job_index])
}
