# platform: host-agnostic
# spec: tests/policy-registry-member-test.sh -- a library cannot excuse package work its workflows directly or transitively perform.
BEGIN{FS="\t"}
$1=="member" {known[$2]=1; if($3=="workflow")roots[$2]=1;next}
$1=="producer" {producer[$2]=1;next}
$1=="package" {publishing[$2]=1;next}
$1=="unresolved" {opaque[$2]=1;next}
$1=="edge" {edges[$2,++edge_count[$2]]=$3;next}
{malformed=1}
function reaches_package(member, i,child) {
 if(seen[member]++)return 0
 if(producer[member] || publishing[member])return 1
 if(opaque[member])unresolved=1
 for(i=1;i<=edge_count[member];i++) {
  child=edges[member,i]
  if(known[child]) {if(reaches_package(child))return 1}
  else if(child!~/^tests?\//)unresolved=1
 }
 return 0
}
END {
 if(malformed)exit 2
 for(member in known)if(producer[member])found=1
 for(workflow in roots) {
  for(member in seen)delete seen[member]
  if(reaches_package(workflow))reached=1
 }
 printf "%d\t%d\t%d\n",found,reached,unresolved
}
