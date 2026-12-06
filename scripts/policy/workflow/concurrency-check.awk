# platform: host-agnostic
# spec: tests/policy-workflow-concurrency-test.sh -- non-erasing symbolic identity, unknown queue values and common numeric boundary proofs prevent finite sample strings from masquerading as run isolation.
function emit(event,status,message) {print "result\trelease-concurrency\t" status "\t" enc(event) "\t" enc(message) "\t-";if(status=="fail")code=1}
function unknown(message, id) {id=make("string","");unavailable[id]=message;return id}
# spec: https://docs.github.com/en/actions/reference/workflows-and-actions/contexts#github-context
#       PR refs are fully formed refs. Workflow run IDs start with a decimal digit.
# spec: https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#concurrency
#       Concurrency group comparison ignores case. Prove separation with ASCII prefixes.
function queue_prefixes_separate(left,left_tail,right,right_tail, common) {
 if(left~/[^ -~]/ || right~/[^ -~]/)return 0
 common=length(left)<length(right)?length(left):length(right)
 if(tolower(substr(left,1,common))!=tolower(substr(right,1,common)))return 1
 if(length(left)<length(right))
  return left_tail=="end" || (left_tail=="decimal" && substr(right,common+1,1)!~/[0-9]/)
 if(length(right)<length(left))
  return right_tail=="end" || (right_tail=="decimal" && substr(left,common+1,1)!~/[0-9]/)
 return (left_tail=="end" && right_tail=="decimal") || (right_tail=="end" && left_tail=="decimal")
}
function identity_prefix(pattern,marker) {return substr(pattern,1,index(pattern,marker)-1)}
function verify_job_groups(marker, job,c,path,group,expression,prefix,tail) {
 for(job=1;job<=job_count;job++) {
  path=job_concurrency[job]
  group=(kinds[path]=="map"?path "/group":path)
  if(kinds[group]!="scalar" || types_model[group]!="string" || value_model[group]=="")
   fail("unsupported job concurrency group at " path)
  expression=index(value_model[group],"${{")
  prefix=expression?substr(value_model[group],1,expression-1):value_model[group]
  tail=expression?"unknown":"end"
  for(c=1;c<=n;c++)
   if((c in run_pattern) && !queue_prefixes_separate(identity_prefix(run_pattern[c],marker),"decimal",prefix,tail))
    fail("cannot prove job concurrency is separate from release run groups at " path)
  if(pr_pattern!="" && !queue_prefixes_separate(identity_prefix(pr_pattern,marker) "refs/","unknown",prefix,tail))
   fail("cannot prove job concurrency is separate from release PR groups at " path)
 }
}
function cancellation( p) {
 p="$/concurrency/cancel-in-progress"
 if(!(p in kinds) || types_model[p]=="null")return boolean(0)
 if(kinds[p]!="scalar" || types_model[p]!~/^(boolean|string)$/)fail("unsupported concurrency cancellation value")
 return evaluate_expression(value_model[p])
}
FILENAME==ARGV[1] {
 if($1~/^(map|list|scalar)$/) {
  kinds[$2]=$1;types_model[$2]=$3;value_model[$2]=decode($4)
  if($2~/^[$]\/jobs\/[^\/]+\/concurrency$/)job_concurrency[++job_count]=$2
 }
 next
}
FILENAME==ARGV[2] {if(NF!=1 || $0!~/^[a-z][a-z0-9_]*$/ || case_seen[$0]++)fail("invalid queue case catalog");events[++n]=$0;next}
END {
 if(failed)exit 2
 if(n<3)fail("queue case coverage is incomplete")
 has_group=(kinds["$/concurrency"]=="map" && kinds["$/concurrency/group"]=="scalar" && types_model["$/concurrency/group"]=="string")
 if(!has_group) {for(i=1;i<=n;i++)emit(events[i],"fail","release concurrency needs a group mapping preserving queue identity");exit 1}
 # spec: tests/policy-workflow-concurrency-test.sh -- GitHub's optional maximum queue cannot accompany the required PR cancellation.
 queue_node="$/concurrency/queue"
 if(queue_node in kinds) {
  if(kinds[queue_node]!="scalar" || types_model[queue_node]!="string" || value_model[queue_node]!~/^(single|max)$/)
   fail("unsupported concurrency queue mode")
  queue_mode=value_model[queue_node]
 }
 computed_reference=0;inspection=1;render_template(value_model["$/concurrency/group"]);cancellation();inspection=0
 if(computed_reference)fail("computed queue-property access needs a registered proof adapter")
 for(reference in references)if(reference!~/^github\/(event_name|ref|run_id)$/)fail("unproven queue context: " reference)
 marker=sprintf("%c",1);all_start=1;all_end=1;same_pattern=1
 if(index(value_model["$/concurrency/group"],marker))fail("concurrency group contains a reserved control character")
 for(i=1;i<=n;i++) {
  event=events[i];is_pr=(event=="pull_request")
  root=make("map","");github=make("map","");put(root,"github",github)
  put(github,"event_name",make("string",event));identity=make("string",marker);symbolic[identity]=1
  put(github,"ref",is_pr?identity:unknown("non-PR ref is not a fixed queue fact"))
  put(github,"run_id",is_pr?unknown("PR grouping may not depend on its run ID"):identity)
  group=render_template(value_model["$/concurrency/group"]);cancel=cancellation()
  if(types[cancel]!="boolean")fail("concurrency cancellation must resolve to a boolean")
  message="";status="pass"
  if(!has_symbol(group)) {status="fail";message="queue group does not preserve " (is_pr?"the PR ref":"the run ID")}
  else {
   text=string(group)
   if(!index(text,marker))fail("transformed queue identity needs a registered proof adapter")
   if(is_pr)pr_pattern=text
   else {
    run_pattern[i]=text
    if(!non_pr++)first_pattern=text;else if(text!=first_pattern)same_pattern=0
    after=substr(text,2,1);before=substr(text,length(text)-1,1)
    starts=(substr(text,1,1)==marker && (length(text)==1 || (after!=marker && after!~/[0-9]/)))
    ends=(substr(text,length(text),1)==marker && (length(text)==1 || (before!=marker && before!~/[0-9]/)))
    if(!starts)all_start=0;if(!ends)all_end=0
   }
  }
  if(truth(cancel)!=is_pr) {status="fail";message=message (message==""?"":"; ") (is_pr?"PR runs must supersede their ref":"a non-PR run can be cancelled")}
  if(is_pr && queue_mode=="max") {status="fail";message=message (message==""?"":"; ") "queue: max is incompatible with required PR cancellation"}
  statuses[i]=status;messages[i]=(message==""?"symbolic queue identity and cancellation satisfy the contract":message)
 }
 if(non_pr && !same_pattern && !all_start && !all_end)fail("cannot prove cross-event uniqueness of this numeric identity arrangement")
 for(i=1;i<=n;i++)
  if(pr_pattern!="" && (i in run_pattern) &&
     !queue_prefixes_separate(identity_prefix(pr_pattern,marker) "refs/","unknown",identity_prefix(run_pattern[i],marker),"decimal"))
   fail("cannot prove PR and non-PR concurrency groups are distinct")
 verify_job_groups(marker)
 for(i=1;i<=n;i++)emit(events[i],statuses[i],messages[i])
 exit code
}
