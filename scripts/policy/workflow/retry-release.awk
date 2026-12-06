# platform: host-agnostic
# spec: tests/policy-publish-retry-scoped-test.sh -- prove the caller's failed-job guard and the producer's closed result gate.
BEGIN{FS="\t"}
function reject(message) {violation=1;print message > "/dev/stderr";exit 1}
function retry_expression(text) {
 if(text!~/^\$[{][{].*[}][}]$/)return ""
 sub(/^\$[{][{][ \t]*/,"",text);sub(/[ \t]*[}][}]$/,"",text)
 return text
}
function needs(source,path,name, i) {
 if(kind[source,path]=="scalar")return value[source,path]==name
 for(i=0;(source SUBSEP path "/" i) in kind;i++)if(value[source,path "/" i]==name)return 1
 return 0
}
function effective_permissions(source,path, p,n) {
 if(kind[source,path]=="")path="$/permissions"
 if(kind[source,path]!="map" || value[source,path "/contents"]!="read" ||
    value[source,path "/actions"]!="write")return 0
 for(p=0;p<count[source];p++)if(index(paths[source,p],path "/")==1)n++
 return n==2
}
function required(source,path) {
 return !((source SUBSEP path "/continue-on-error") in kind) ||
        (type[source,path "/continue-on-error"]=="boolean" && value[source,path "/continue-on-error"]=="false")
}
function retry_caller( publish,repeat,pub,version,parts,source,guard,i,facts,expected,needed,status,object,condition,allowed,workflow_file,replay_artifact,replay_selection,replay_input) {
 source="caller"
 publish=caller_job["publish"];repeat=caller_job["retry"]
 if(publish=="" || repeat=="" || caller_count["publish"]!=1 || caller_count["retry"]!=1)
  reject("the caller needs one recognized shared publication and one shared retry")
 pub="$/jobs/" publish;guard="$/jobs/" repeat
 if(!effective_permissions(source,guard "/permissions") || !required(source,guard))reject("retry must use scoped actions write authority")
 if(!needs(source,guard "/needs",publish))reject("retry must await its own publication result")
 version=retry_expression(value[source,pub "/with/version"])
 if(version!~/^needs[.][A-Za-z_][A-Za-z0-9_-]*[.]outputs[.][A-Za-z_][A-Za-z0-9_-]*$/ ||
    version!=retry_expression(value[source,guard "/with/version"]))
  reject("retry needs the exact version output that publication attempted")
 split(version,parts,"[.]")
 if(!needs(source,pub "/needs",parts[2]) || !needs(source,guard "/needs",parts[2]))
  reject("publication and retry must both depend on their version source")
 if(type[source,"$/on/workflow_dispatch/inputs/reconcile/type"]!="string" ||
    value[source,"$/on/workflow_dispatch/inputs/reconcile/type"]!="boolean")
  reject("the release workflow must accept a boolean reconcile dispatch input")
 replay_artifact=value[source,pub "/with/final-byte-replay-artifact"]
 replay_selection=value[source,guard "/with/final-byte-replay"]
 if(replay_artifact!="" || replay_selection!="") {
  replay_input="$/on/workflow_dispatch/inputs/final_byte_replay"
  if(retry_expression(replay_artifact)!~/^inputs[.]final_byte_replay[ ]+&&[ ]+'[A-Za-z0-9][A-Za-z0-9_.-]*'[ ]+[|][|][ ]+''$/ ||
     retry_expression(replay_selection)!="inputs.final_byte_replay == true" ||
     value[source,replay_input "/type"]!="boolean" ||
     type[source,replay_input "/default"]!="boolean" || value[source,replay_input "/default"]!="false")
   reject("retry must retain the same default-off final-byte replay selection as publication")
  replay_requested=1
 }
 workflow_file=value[source,guard "/with/release-workflow"]
 if(workflow_file=="")workflow_file="release.yml"
 if(workflow_file!=entry)reject("retry must dispatch its own release workflow")
 condition=value[source,guard "/if"]
 if(condition=="")reject("retry requires an explicit failed-publication condition")
 split("success failure cancelled skipped",facts," ")
 for(i=1;i<=4;i++) {
  root=make("map","");needed=make("map","");object=make("map","");status=make("map","")
  put(object,"result",make("string",facts[i]));put(needed,publish,object);put(root,"needs",needed)
  put(status,"success",boolean(facts[i]=="success"));put(status,"failure",boolean(facts[i]=="failure"))
  put(status,"cancelled",boolean(facts[i]=="cancelled"));put(root,"status",status)
  allowed=truth(evaluate_expression(condition)) && (has_status || facts[i]=="success")
  expected=facts[i]=="failure"
  if(allowed!=expected)reject("retry eligibility must be exactly the failed publication outcome")
 }
}
function commands(text, lines,n,i,line,result) {
 n=split(text,lines,"\n")
 for(i=1;i<=n;i++) {
  line=lines[i];sub(/^[ \t]+/,"",line);sub(/[ \t]+$/,"",line)
  if(line!="" && line!~/^#/)result=result line "\n"
 }
 return result
}
function standard_run(path) {
 return value["reusable",path "/working-directory"]~/^[.]?$/ && value["reusable",path "/shell"]~/^(bash|sh)?$/
}
function retry_reusable( path,installer,decision,dispatch,command,facts,i,status,steps,object,outputs,condition,selected,dispatch_lines,dispatch_command,replay_input,replay_tail) {
 if(kind["reusable","$/on"]!="map" || kind["reusable","$/on/workflow_call"]!="map" || reusable_events!=1 ||
    value["reusable","$/on/workflow_call/inputs/version/type"]!="string" ||
    value["reusable","$/on/workflow_call/inputs/version/required"]!="true" ||
    value["reusable","$/on/workflow_call/inputs/release-workflow/type"]!="string" ||
    value["reusable","$/on/workflow_call/inputs/release-workflow/default"]!="release.yml" ||
    value["reusable","$/on/workflow_call/inputs/release-workflow/required"]!="false")
  reject("the retry workflow must be called with a version and default to release.yml")
 if(reusable_jobs!=1 || (("reusable" SUBSEP reusable_job "/if") in kind) ||
    !effective_permissions("reusable",reusable_job "/permissions") ||
    (("reusable" SUBSEP reusable_job "/defaults/run") in kind) ||
    (("reusable" SUBSEP "$/defaults/run") in kind))
  reject("the shared retry needs one required job with only contents read and actions write")
 path=reusable_job "/steps";installer=path "/0";decision=path "/1";dispatch=path "/2"
 if(kind["reusable",path]!="list" || (("reusable" SUBSEP path "/3") in kind) ||
    value["reusable",installer "/uses"]!~/^Mavergreen\/shipyard\/[.]github\/actions\/install@[^ \t]+$/ ||
    !required("reusable",installer) || (("reusable" SUBSEP installer "/if") in kind))
  reject("the retry job must first select the shared native decision helper")
 if(value["reusable",decision "/id"]!="decide" ||
    retry_expression(value["reusable",decision "/env/VERSION"])!="inputs.version" ||
    value["reusable",decision "/env/REPO_URL"]!~/^\$[{][{][ \t]*github[.]server_url[ \t]*[}][}]\/\$[{][{][ \t]*github[.]repository[ \t]*[}][}]$/ ||
    retry_expression(value["reusable",decision "/env/REF"])!="github.ref" ||
    retry_expression(value["reusable",decision "/env/RECONCILE"])!="github.event.inputs.reconcile" ||
    !required("reusable",decision) || !standard_run(decision) ||
    (("reusable" SUBSEP decision "/if") in kind))
  reject("retry must bind the version, repository, branch and reconcile flag of the caller")
 command="set -eu\nanswer=\"$(sh \"$SHIPYARD_SCRIPTS/retry-decision.sh\" \"$VERSION\" \"$REPO_URL\" \"$REF\" \"$RECONCILE\")\"\necho \"$answer\"\necho \"answer=$answer\" >> \"$GITHUB_OUTPUT\"\n"
 if(commands(value["reusable",decision "/run"])!=command)
  reject("retry must publish only the unchanged successful decision result")
 command="gh workflow run \"$RELEASE_WORKFLOW\" --repo \"$GITHUB_REPOSITORY\" --ref main -f reconcile=true"
 replay_input="$/on/workflow_call/inputs/final-byte-replay"
 if(kind["reusable",replay_input]!="") {
  if(value["reusable",replay_input "/type"]!="boolean" ||
     type["reusable",replay_input "/required"]!="boolean" || value["reusable",replay_input "/required"]!="false" ||
     type["reusable",replay_input "/default"]!="boolean" || value["reusable",replay_input "/default"]!="false" ||
     retry_expression(value["reusable",dispatch "/env/FINAL_BYTE_REPLAY"])!="inputs.final-byte-replay")
   reject("the reusable retry must accept a default-off boolean replay selection")
  replay_tail="set --\ncase \"$FINAL_BYTE_REPLAY\" in\ntrue) set -- -f final_byte_replay=true ;;\nfalse) : ;;\n*) exit 2 ;;\nesac\n"
  command=command " \"$@\""
 } else if(replay_requested || value["reusable",dispatch "/env/FINAL_BYTE_REPLAY"]!="")
  reject("the reusable retry must forward the requested final-byte replay")
 dispatch_command=commands(value["reusable",dispatch "/run"])
 split(dispatch_command,dispatch_lines,"\n")
 if(dispatch_lines[1]!="set -eu" || dispatch_lines[2]!~/^echo "::notice::[^"`\\]*"$/ ||
    index(dispatch_lines[2],"$VERSION")==0 ||
    dispatch_command!=("set -eu\n" dispatch_lines[2] "\n" replay_tail command "\n") ||
    !standard_run(dispatch) ||
    retry_expression(value["reusable",dispatch "/env/RELEASE_WORKFLOW"])!="inputs.release-workflow" ||
    retry_expression(value["reusable",dispatch "/env/GH_TOKEN"])!="github.token" ||
    retry_expression(value["reusable",dispatch "/env/VERSION"])!="inputs.version" || !required("reusable",dispatch))
  reject("retry must dispatch with the caller token, same workflow, main ref and reconcile=true")
 condition=value["reusable",dispatch "/if"]
 if(condition=="")reject("dispatch requires an explicit retry-decision condition")
 split("RETRY SKIP=not-main SKIP=reconcile-run SKIP=tag-free",facts," ")
 for(i=0;i<=4;i++) {
  root=make("map","");steps=make("map","");object=make("map","");outputs=make("map","");status=make("map","")
  put(outputs,"answer",make("string",facts[i]));put(object,"outputs",outputs);put(steps,"decide",object);put(root,"steps",steps)
  put(status,"success",boolean(i!=0));put(status,"failure",boolean(i==0));put(status,"cancelled",boolean(0));put(root,"status",status)
  selected=truth(evaluate_expression(condition)) && (has_status || i!=0)
  if(selected!=(i==1))reject("dispatch must be selected only by the exact RETRY result")
 }
}
$1~/^(map|list|scalar)$/ {
 source=FILENAME==caller?"caller":"reusable";path=decode($2)
 kind[source,path]=$1;type[source,path]=$3;value[source,path]=decode($4)
 paths[source,count[source]++]=path
 if(source=="caller" && path~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/uses$/) {
  split(path,segments,"/");use=tolower(value[source,path])
  if(use~/^(\.\/|mavergreen\/shipyard\/)[.]github\/workflows\/publish-release[.]yml(@[^ \t]+)?$/)role="publish"
  else if(use~/^(\.\/|mavergreen\/shipyard\/)[.]github\/workflows\/retry-release[.]yml(@[^ \t]+)?$/)role="retry"
  else next
  caller_job[role]=segments[3];caller_count[role]++
 }
 if(source=="reusable" && path~/^[$]\/jobs\/[^\/]+$/) {reusable_job=path;reusable_jobs++}
 if(source=="reusable" && path~/^[$]\/on\/[^\/]+$/)reusable_events++
}
END {
 if(violation)exit 1
 if(failed)exit 2
 retry_caller()
 retry_reusable()
 print "caller\tretry follows exactly its failed publication and uses the same attempted version"
 print "reusable\tonly the exact tag decision can re-dispatch main with reconcile enabled"
}
