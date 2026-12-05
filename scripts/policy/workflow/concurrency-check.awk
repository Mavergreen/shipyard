# platform: host-agnostic
# spec: tests/policy-workflow-concurrency-test.sh -- non-erasing symbolic identity, unknown queue values and common numeric boundary proofs prevent finite sample strings from masquerading as run isolation.
function emit(event,status,message) {print "result\trelease-concurrency\t" status "\t" enc(event) "\t" enc(message) "\t-";if(status=="fail")code=1}
function unknown(message, id) {id=make("string","");unavailable[id]=message;return id}
# spec: https://docs.github.com/en/actions/reference/workflows-and-actions/contexts#github-context
#       PR refs are fully formed refs. Workflow run IDs start with a decimal digit.
# spec: https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#concurrency
#       Concurrency group comparison ignores case. Prove separation with ASCII prefixes.
function queue_namespaces_separate(pr_group,run_group,marker, pr_prefix,run_prefix,common) {
 pr_prefix=substr(pr_group,1,index(pr_group,marker)-1) "refs/"
 run_prefix=substr(run_group,1,index(run_group,marker)-1)
 if(pr_prefix~/[^ -~]/ || run_prefix~/[^ -~]/)return 0
 common=length(pr_prefix)<length(run_prefix)?length(pr_prefix):length(run_prefix)
 if(tolower(substr(pr_prefix,1,common))!=tolower(substr(run_prefix,1,common)))return 1
 return length(pr_prefix)>length(run_prefix) && substr(pr_prefix,common+1,1)!~/[0-9]/
}
function cancellation( p) {
 p="$/concurrency/cancel-in-progress"
 if(!(p in kinds) || types_model[p]=="null")return boolean(0)
 if(kinds[p]!="scalar" || types_model[p]!~/^(boolean|string)$/)fail("unsupported concurrency cancellation value")
 return evaluate_expression(value_model[p])
}
FILENAME==ARGV[1] {
 if($1~/^(map|list|scalar)$/) {kinds[$2]=$1;types_model[$2]=$3;value_model[$2]=decode($4)}
 next
}
FILENAME==ARGV[2] {if(NF!=1 || $0!~/^[a-z][a-z0-9_]*$/ || case_seen[$0]++)fail("invalid queue case catalog");events[++n]=$0;next}
END {
 if(failed)exit 2
 if(n<3)fail("queue case coverage is incomplete")
 has_group=(kinds["$/concurrency"]=="map" && kinds["$/concurrency/group"]=="scalar" && types_model["$/concurrency/group"]=="string")
 if(!has_group) {for(i=1;i<=n;i++)emit(events[i],"fail","release concurrency needs a group mapping preserving queue identity");exit 1}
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
  statuses[i]=status;messages[i]=(message==""?"symbolic queue identity and cancellation satisfy the contract":message)
 }
 if(non_pr && !same_pattern && !all_start && !all_end)fail("cannot prove cross-event uniqueness of this numeric identity arrangement")
 for(i=1;i<=n;i++)
  if(pr_pattern!="" && (i in run_pattern) && !queue_namespaces_separate(pr_pattern,run_pattern[i],marker))
   fail("cannot prove PR and non-PR concurrency groups are distinct")
 for(i=1;i<=n;i++)emit(events[i],statuses[i],messages[i])
 exit code
}
