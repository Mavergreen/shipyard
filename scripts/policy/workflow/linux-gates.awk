# platform: host-agnostic
# spec: tests/policy-linux-gate-first-test.sh -- a typed local caller inherits its runner closure and a successful Linux predecessor must be unavoidable.
function record(state,subject,reason,remedy) {
 print "result\t" contract "\t" state "\t" subject "\t" enc(reason) "\t" enc(remedy)
 count++;if(state=="fail")failed_check=1;if(state=="blocked")blocked=1
}
function declared_shared_linux(target, part, reference) {
 if(split(target,part,"/")!=5 || tolower(part[1])!="mavergreen" || tolower(part[2])!="shipyard" ||
    part[3]!=".github" || part[4]!="workflows")return 0
 if(split(part[5],reference,"@")!=2 || reference[2]!~/^v1([.][0-9]+[.][0-9]+)?$/)return 0
 return reference[1] in shared_linux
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
 } else if(declared_shared_linux(target))p="linux"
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
function provides_gate(wf,j, target,k,child,condition) {
 if(contract=="linux-gate-first" || early[wf,j])return 1
 if(contract=="version-linux-gate")return 0
 target=uses[wf,j]
 if(target!~/^[.]\/[.]github\/workflows\//)return 0
 target=enc(substr(target,3))
 for(k=1;k<=jobs[target];k++) {
  child=job[target,k];condition=conditions[target,child];gsub(/[ \t\r\n]/,"",condition)
  if(needs_count[target,child] || tolerates_failure[target,child] || (condition!="" && condition!~/^(success\(\)|[$][{][{]success\(\)[}][}])$/))continue
  if(provides_gate(target,child))return 1
 }
 return 0
}
# spec: tests/lifecycle-preflight-test.sh -- a job without uses must not reach a function as a never-assigned element:
#       GNU awk 5.2 then frees it twice and 5.3 aborts reading it ("fixtype: expected Node_val").
function uses_of(wf,j) {return ((wf,j) in uses)?uses[wf,j]:""}
function publisher_target(target) {
 return target~/^[.]\/[.]github\/workflows\/publish-release[.]ya?ml$/ ||
        tolower(target)~/^mavergreen\/shipyard\/[.]github\/workflows\/publish-release[.]ya?ml@v1([.][0-9]+[.][0-9]+)?$/
}
# spec: tests/policy-packaged-release-model-test.sh -- packaged outputs preserve expression and quoted-literal boundaries.
function packaged_publisher_bound(wf,j, prefix,condition) {
 prefix="^[ \t]*[$][{][{][ \t]*needs[.]version-check[.]outputs[.]"
 condition=conditions[wf,j];sub(/^[ \t]*/,"",condition);sub(/[ \t]*$/,"",condition)
 if(condition~/^[$][{][{].*[}][}]$/)condition=substr(condition,4,length(condition)-5)
 return product_input[wf,j]==publish_product[wf,"version-check"] &&
        version_input[wf,j]~(prefix "version[ \t]*[}][}][ \t]*$") &&
        mode_input[wf,j]~(prefix "mode[ \t]*[}][}][ \t]*$") &&
        condition~/^[ \t]*needs[.]version-check[.]outputs[.]publish[ \t]*==[ \t]*\047yes\047[ \t]*$/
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
  if(platform=="linux" && (topology_only || !tolerates_failure[wf,dep]) && provides_gate(wf,dep)) {result="required";break}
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
 if($1=="early") {
  early[$2,$3]=1;publish_policy[$2,$3]=$4;publish_product[$2,$3]=$5;publish_output[$2,$3]=$6
 }
 if($1=="platform") {
  if($3=="mac")mac[$2,$4]=1
  if($3=="linux")linux[$2,$4]=1
  if($3=="unknown")unknown[$2,$4]=1
 }
 next
}
FILENAME==shared_catalog {
 if($0!~/^[a-z][a-z0-9-]+[.]yml$/ || shared_linux[$0]++)fail("invalid shared Linux workflow identity")
 shared_count++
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
 if(path=="$/jobs/" j "/with/version" && $1=="scalar")version_input[wf,j]=value
 if(path=="$/jobs/" j "/with/product" && $1=="scalar")product_input[wf,j]=value
 if(path=="$/jobs/" j "/with/release-mode" && $1=="scalar")mode_input[wf,j]=value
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
 if(!shared_count)fail("shared Linux workflow catalog is empty")
 for(wf in source) {
  if(contract!="linux-gate-first" && wf!=ENVIRON["SHIPYARD_EARLY_RELEASE"])continue
  if(contract=="pins-early" && ENVIRON["SHIPYARD_EARLY_CALLER"]=="")continue
  if(!jobs[wf] || (events[wf]==1 && called[wf]))continue
  file=wf;sub(/^.*\//,"",file)
  if(contract=="version-linux-gate") {
   applicable=registered[wf,"version-check"]
   for(i=1;i<=jobs[wf];i++) {
    j=job[wf,i]
    if(publisher_target(uses_of(wf,j)) || likely_linux(wf,j)=="mac")applicable=1
   }
   if(!applicable)continue
   if(!registered[wf,"version-check"]) {
    record("fail",wf,"the release has no version-check job","add a required Ubuntu job using the shared version preflight");continue
   }
   if(likely_linux(wf,"version-check")!="linux" || tolerates_failure[wf,"version-check"] ||
      conditions[wf,"version-check"]!="" || !early[wf,"version-check"]) {
    record("blocked",wf ":version-check","required Ubuntu version derivation and publishing validation cannot be verified","bind the exact derived tag and publish decision using a required shared version check");continue
   }
   record("pass",wf ":version-check","required Ubuntu work validates the derived tag with its publish decision","-")
  }
  for(i=1;i<=jobs[wf];i++) {
   j=job[wf,i];platform=likely_linux(wf,j);subject=wf ":" j
   if(platform=="unknown") {
    record("blocked",subject,"runner or reusable source cannot be verified","use a literal runner or fully resolved local workflow");continue
   }
   publisher=(contract=="version-linux-gate" && publisher_target(uses_of(wf,j)))
   if(platform!="mac" && !publisher)continue
   outcome=required_linux(wf,j)
   if(publisher) {
    if(publish_policy[wf,"version-check"]~/^packaged-(manual|reconcile)$/)bound=packaged_publisher_bound(wf,j)
   else {
    input=version_input[wf,j];condition=conditions[wf,j]
    published_mode=mode_input[wf,j];gsub(/[ \t\r\n]/,"",published_mode)
    target_ok=(publish_policy[wf,"version-check"]!="untagged-port" ||
               (product_input[wf,j]==publish_product[wf,"version-check"] && published_mode=="${{needs.version-check.outputs.mode}}"))
    gsub(/[ \t\r\n]/,"",input);gsub(/[ \t\r\n]/,"",condition)
    if(condition~/^[$][{][{].*[}][}]$/)condition=substr(condition,4,length(condition)-5)
    bound=(target_ok && input=="${{needs.version-check.outputs.tag}}" &&
           condition=="needs.version-check.outputs." publish_output[wf,"version-check"] "==\047yes\047")
   }
   if(outcome=="required" && bound && duplicate_needs[wf,j,"version-check"])
     record("pass",subject,"the publisher requires the same validated tag and an affirmative publish decision","-")
    else record("fail",subject,"the publisher is not bound to the required version and publish-decision outputs","require version-check and consume its exact tag and publishing outputs")
    continue
   }
   if(outcome=="required") {
    reason=(contract=="linux-gate-first"?(topology_only?"Linux work precedes this Mac job":"successful Linux work precedes this Mac job"):"the required " contract " check precedes this Mac job")
    record("pass",subject,reason,"-")
   } else if(contract=="linux-gate-first" && grandfather[file ":" j])record("exempt-with-record",subject,"the exact repository and job have an existing Linux gate allowance","remove the allowance when the job has a Linux predecessor")
   else if(outcome=="unknown")record("blocked",subject,"the Linux runner or the required dependency condition is unresolved","use a complete local runner and required needs declaration")
   else if(contract=="linux-gate-first")record("fail",subject,"no successful Ubuntu or shared Linux workflow precedes the Mac job","require a Linux gate through needs before taking a Mac runner")
   else record("fail",subject,"no required Linux predecessor runs the bound " contract " check","run the shared preflight on the exact release inputs before taking a Mac runner")
  }
 }
 if(!count)record("not-applicable",".","no applicable Mac release jobs or selected gate inputs","-")
 print "complete\t" count
 exit (blocked?2:failed_check?1:0)
}
