# platform: host-agnostic
# spec: tests/policy-workflow-expressions-test.sh -- complete typed expression entry point.
FILENAME==context {
 if($1 ~ /^(map|list|scalar)$/) {
  path=decode($2);id=make($1=="scalar"?$3:$1,$1=="scalar"?decode($4):"");paths[path]=id
  if(path=="$")root=id
  else {parent=path;sub(/\/[^\/]*$/,"",parent);key=pointer_decode(substr(path,length(parent)+2));pid=paths[parent];if((pid SUBSEP fold(key)) in members)fail("case-insensitive context key collision");put(pid,key,id)}
 }
 next
}
{expression=expression $0 "\n"}
END {
 if(failed)exit 2
 sub(/^[ \r\n\t]+/,"",expression);sub(/[ \r\n\t]+$/,"",expression)
 if(substr(expression,1,3)=="${{") {if(substr(expression,length(expression)-1)!="}}")fail("unclosed expression wrapper");expression=substr(expression,4,length(expression)-5)}
 position=1;token();result=logical_or(0);if(lexeme!="end")fail("trailing expression tokens")
 if(inspection) {for(reference=0;reference<reference_count;reference++)print "reference\t" enc(reference_order[reference]);print "reference-count\t" (reference_count+0);exit 0}
 if(types[result] ~ /^(map|list|projection)$/) {value=json(result);kind="json"}else {value=values[result];kind=types[result]}
 print "value\t" kind "\t" enc(value)
 print "truth\t" (truth(result)?"true":"false")
 print "status-function\t" (has_status?"true":"false")
}
