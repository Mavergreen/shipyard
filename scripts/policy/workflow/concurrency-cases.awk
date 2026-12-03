# platform: host-agnostic
# spec: tests/policy-workflow-concurrency-test.sh -- a closed source event set, plus the family release events, defines complete queue-property subjects.
BEGIN {FS="\t"}
function die(message) {failed=1;print "workflow-concurrency: " message > "/dev/stderr";exit 2}
function source_event(event) {
 if(event!~/^[a-z][a-z0-9_]*$/)die("unsupported trigger name")
 if(event=="workflow_call")die("workflow_call concurrency needs a closed caller-event model")
 if(!declared[event]++)source_order[++source_count]=event
}
function add(event) {if(!seen[event]++)events[++n]=event}
$1~/^(map|list|scalar)$/ {
 if($2=="$/on") {on_kind=$1;on_type=$3;on_value=$4}
 if($2~/^[$]\/jobs\/[^\/]+$/ && $1=="map")jobs++
 if(index($2,"$/on/")==1) {
  child=substr($2,6)
  if(index(child,"/"))next
  if(on_kind=="map") {
   if($1!="map" && !($1=="scalar" && $3=="null"))die("event configuration must be a mapping or null")
   source_event(child)
  } else if(on_kind=="list") {
   if(child!~/^(0|[1-9][0-9]*)$/ || $1!="scalar" || $3!="string")die("trigger list needs literal event names")
   source_event($4)
  }
 }
}
END {
 if(failed)exit 2
 if(!jobs)die("workflow has no job subjects")
 if(on_kind=="scalar") {if(on_type!="string")die("trigger must be a literal event name");source_event(on_value)}
 else if(on_kind!~/^(map|list)$/)die("workflow trigger set is unavailable")
 if(!source_count)die("workflow trigger set is empty")
 add("pull_request");add("push");add("workflow_dispatch")
 for(i=1;i<=source_count;i++)add(source_order[i])
 for(i=1;i<=n;i++)print events[i]
}
