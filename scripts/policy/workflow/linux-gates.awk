# platform: host-agnostic
# spec: tests/policy-linux-gate-first-test.sh -- a typed local caller inherits its runner closure and a successful Linux predecessor must be unavoidable.
function record(state,subject,reason,remedy) {
 print "result\tlinux-gate-first\t" state "\t" subject "\t" enc(reason) "\t" enc(remedy)
 count++;if(state=="fail")failed_check=1;if(state=="blocked")blocked=1
}
function likely_linux(wf,j, key,target,i,child,p,all,uncertain,mac_work) {
 key=wf SUBSEP j
 if(key in runner)return runner[key]
 if(active_runner[key]++)fail("local reusable workflow call cycle")
 target=uses[key];all=1
 if(target=="") {
  if(mac[key])p="mac"
  else if(unknown[key])p="unknown"
  else if(linux[key])p="linux"
  else p="other"
 } else if(target~/^[.]\/[.]github\/workflows\/[^\/]+[.]ya?ml$/) {
  target=enc(substr(target,3));if(!(target in source) || !called[target])p="unknown"
  else {
   for(i=1;i<=jobs[target];i++) {
    child=likely_linux(target,job[target,i]);if(child=="mac")mac_work=1
    if(child=="unknown")uncertain=1
    if(child!="linux")all=0
   }
   p=(mac_work?"mac":uncertain?"unknown":all && jobs[target]?"linux":"other")
  }
 } else if(tolower(target)~/^mavergreen\/shipyard\/[.]github\/workflows\/[^\/@]+[.]ya?ml@v1([.][0-9]+[.][0-9]+)?$/)p="linux"
 else p="other"
 active_runner[key]--
 return runner[key]=p
}
function ordinary_condition(wf,j, condition,normalized) {
 condition=conditions[wf,j];normalized=condition;gsub(/[ \t\r\n]/,"",normalized)
 if(normalized~/^[$][{][{].*[}][}]$/)normalized=substr(normalized,4,length(normalized)-5)
 if(normalized=="" || normalized=="success()")return "required"
 inspection=1;evaluate_expression(condition);inspection=0
 if(!has_status)return "required"
 if(normalized~/^(always\(\)|!cancelled\(\)|failure\(\)|cancelled\(\))$/)return "unsafe"
 return "unknown"
}
function required_linux(wf,j, key,k,dep,platform,outcome,result,condition) {
 key=wf SUBSEP j
 if(key in required_runner)return required_runner[key]
 if(active_needs[key]++)fail("workflow prerequisites contain a cycle")
 condition=(topology_only?"required":ordinary_condition(wf,j))
 result=(condition=="unknown"?"unknown":"absent")
 if(condition=="required")for(k=1;k<=needs_count[wf,j];k++) {
  dep=needs[wf,j,k]
  if(!registered[wf,dep])fail("workflow prerequisite is missing")
  platform=likely_linux(wf,dep)
  if(platform=="linux" && (topology_only || !tolerates_failure[wf,dep])) {result="required";break}
  if(platform=="unknown")result="unknown"
  outcome=required_linux(wf,dep)
  if(outcome=="required") {result=outcome;break}
  if(outcome=="unknown")result=outcome
 }
 active_needs[key]--
 return required_runner[key]=result
}
FILENAME==headers {
 if($1=="model") {workflow[$3]=$2;source[$2]=1}
 if($1=="platform") {
  if($3=="mac")mac[$2,$4]=1
  if($3=="linux")linux[$2,$4]=1
  if($3=="unknown")unknown[$2,$4]=1
 }
 next
}
FILENAME==grandfathering {
 owner=ENVIRON["SHIPYARD_LINUX_GATE_REPO"];prefix="linux-gate " owner " "
 if(owner!="" && index($0,prefix)==1)grandfather[substr($0,length(prefix)+1)]=1
 next
}
{
 wf=workflow[FILENAME];if(wf=="")fail("workflow model identity is missing")
 if($1!~/^(map|list|scalar)$/)next
 path=decode($2);value=decode($4)
 if(path=="$/on" && $1=="scalar")events[wf]=1;else if(path~/^[$]\/on\/[^\/]+$/)events[wf]++
 if((path=="$/on" && value=="workflow_call") || path=="$/on/workflow_call" || (path~/^[$]\/on\/[0-9]+$/ && value=="workflow_call"))called[wf]=1
 if(path!~/^[$]\/jobs\/[A-Za-z_][A-Za-z_0-9_-]*(\/|$)/)next
 n=split(path,p,"/");j=p[3]
 if(n==3) {
  if($1!="map" || registered[wf,j]++)fail("unsupported job declaration")
  job[wf,++jobs[wf]]=j
 }
 if(path~/\/jobs\/[^\/]+\/uses$/ && $1=="scalar" && $3=="string")uses[wf,j]=value
 if(path~/\/jobs\/[^\/]+\/if$/ && $1=="scalar")conditions[wf,j]=value
 if(path~/\/jobs\/[^\/]+\/continue-on-error$/ && ($3!="boolean" || value!="false"))tolerates_failure[wf,j]=1
 if(path~/\/jobs\/[^\/]+\/needs(\/[0-9]+)?$/ && $1=="scalar") {
  if($3!="string" || value!~/^[A-Za-z_][A-Za-z_0-9_-]*$/ || duplicate_needs[wf,j,value]++)fail("unsupported workflow prerequisite")
  needs[wf,j,++needs_count[wf,j]]=value
 }
}
END {
 if(failed)exit 2
 for(wf in source) {
  if(!jobs[wf] || (events[wf]==1 && called[wf]))continue
  file=wf;sub(/^.*\//,"",file)
  for(i=1;i<=jobs[wf];i++) {
   j=job[wf,i];platform=likely_linux(wf,j);subject=wf ":" j
   if(platform=="unknown") {
    record("blocked",subject,"runner or reusable source cannot be verified","use a literal runner or fully resolved local workflow");continue
   }
   if(platform!="mac")continue
   outcome=required_linux(wf,j)
   if(outcome=="required")record("pass",subject,topology_only?"Linux work precedes this Mac job":"successful Linux work precedes this Mac job","-")
   else if(grandfather[file ":" j])record("exempt-with-record",subject,"the exact repository and job have an existing Linux gate allowance","remove the allowance when the job has a Linux predecessor")
   else if(outcome=="unknown")record("blocked",subject,"the Linux runner or the required dependency condition is unresolved","use a complete local runner and required needs declaration")
   else record("fail",subject,"no successful Ubuntu or shared Linux workflow precedes the Mac job","require a Linux gate through needs before taking a Mac runner")
  }
 }
 if(!count)record("not-applicable",".","no applicable Mac runner jobs in the captured workflows","-")
 print "complete\t" count
 exit (blocked?2:failed_check?1:0)
}
