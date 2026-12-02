# platform: host-agnostic
# spec: tests/policy-workflow-capabilities-test.sh -- reusable-only libraries inherit the runnable caller's repository context; uncalled libraries confer no grants on their host.
BEGIN {FS="\t"}
function visit(source, i,target) {
 if(mark[source]==1) {print "workflow-capabilities: local call cycle" > "/dev/stderr";bad=1;return}
 if(mark[source]==2)return
 if(!(source in model)) {print "workflow-capabilities: local callee is unavailable" > "/dev/stderr";bad=1;return}
 mark[source]=1
 for(i=0;i<count[source];i++) {target=edge[source,i];called[target]=1;visit(target)}
 mark[source]=2
}
$1=="workflow" {model[$2]=$3;ordered[total++]=$2;if($4=="entry")roots[n++]=$2;next}
$1=="call" {edge[$2,count[$2]++]=$3;next}
END {for(i=0;i<n;i++)visit(roots[i]);for(i=0;i<total;i++) {source=ordered[i];if(mark[source]==2)print model[source] "\t" (called[source]?1:0)};exit bad?2:0}
