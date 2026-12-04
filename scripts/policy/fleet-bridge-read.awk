# platform: host-agnostic
# spec: tests/policy-fleet-bridge-test.sh -- complete exact source requirements, account identity and typed Fleet outcomes are required before accepting remote evidence.
BEGIN {FS="\t";OFS="\t"}
function problem(s) {print "fleet-bridge: " s > "/dev/stderr";bad=1}
function scalar(p,t) {return types[p]==t}
function value(p) {return values[p]}
function positive(p) {return scalar(p,"number") && value(p)~/^[1-9][0-9]*$/}
function stamp(p, t,y,m,d,h,mi,se,days) {
 t=value(p)
 if(!scalar(p,"string") || t!~/^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/)return 0
 y=substr(t,1,4)+0;m=substr(t,6,2)+0;d=substr(t,9,2)+0
 h=substr(t,12,2)+0;mi=substr(t,15,2)+0;se=substr(t,18,2)+0
 if(y<1 || m<1 || m>12 || h>23 || mi>59 || se>59)return 0
 days=31;if(m==4 || m==6 || m==9 || m==11)days=30
 if(m==2)days=(y%400==0 || (y%4==0 && y%100!=0))?29:28
 return d>=1 && d<=days
}
FILENAME==ARGV[1] {
 if($1=="identity")identity[$2]=$3
 if($1=="desired") {k=$2 SUBSEP $3;required[k]=$4;rules[++n]=$2;subjects[n]=$3}
 next
}
$1=="map" || $1=="list" {
 containers[$2]=$1
 if($2~/^\$\/verdicts\/[0-9]+$/)verdict_maps[$2]=1
 if($2~/^\$\/capabilities\/[0-9]+$/)capability_maps[$2]=1
 next
}
$1=="scalar" {types[$2]=$3;values[$2]=$4;next}
END {
 if(!n || containers["$"]!="map")problem("missing complete desired subjects or report object")
 split("schema command generated complete observed_at checked principal source_revision source_digest policy_version credential_diagnostics capabilities operations pending_interaction results verdicts",known," ")
 for(i in known)allowed[known[i]]=1
 for(p in types) {
  s=p;sub(/^\$\//,"",s);split(s,a,"/");if(!allowed[a[1]])problem("unknown report field")
  if(p~/^\$\/principal\// && p!~/^\$\/principal\/(id|login|host|token_kind)$/)problem("unknown principal field")
  if(p~/^\$\/checked\// && p!~/^\$\/checked\/(repos|prs|issues|runs)$/)problem("unknown checked field")
  if(p~/^\$\/capabilities\/[^\/]+\// && p!~/^\$\/capabilities\/[0-9]+\/(rule|subject|capability|principal|status|locator|sampled_at)$/)problem("unknown capability field")
  if(p~/^\$\/verdicts\/[^\/]+\// && p!~/^\$\/verdicts\/[0-9]+\/(rule|subject|status|observed|remedy)$/)problem("unknown verdict field")
 }
 for(p in containers) {
  if(p=="$")continue
  s=p;sub(/^\$\//,"",s);split(s,a,"/");if(!allowed[a[1]])problem("unknown report container")
  if(p~/^\$\/(principal|checked)\// || p~/^\$\/(capabilities|verdicts)\/[0-9]+\//)problem("unknown nested authorization container")
 }
 if(value("$/schema")!="fleet/v1" || !scalar("$/schema","string") || value("$/command")!="configure" || !scalar("$/command","string"))problem("unsupported Fleet report")
 if(!stamp("$/generated") || !stamp("$/observed_at") || !scalar("$/complete","boolean"))problem("missing completion metadata")
 if(value("$/generated")<started || value("$/generated")>ended ||
    value("$/observed_at")!=value("$/generated"))problem("report is outside this fresh invocation")

 if(value("$/source_revision")!=identity["source-revision"] || !scalar("$/source_revision","string") ||
    value("$/source_digest")!=identity["source-sha256"] || !scalar("$/source_digest","string") ||
    value("$/policy_version")!=identity["policy-version"] || !scalar("$/policy_version","string"))problem("source or policy identity mismatch")
 if(containers["$/principal"]!="map" || !positive("$/principal/id") ||
    !scalar("$/principal/login","string") || value("$/principal/login")!~/^[A-Za-z0-9][A-Za-z0-9-]*$/ ||
    !scalar("$/principal/host","string") || value("$/principal/host")!="github.com" ||
    !scalar("$/principal/token_kind","string") || value("$/principal/token_kind")!~/^(unknown|oauth|classic-pat|fine-grained-pat|app-user|app-installation)$/)problem("missing observed account identity")
 principal="github.com/" value("$/principal/login")
 if(containers["$/checked"]!="map" || !scalar("$/checked/repos","number") || value("$/checked/repos")!="1")problem("exactly one repository must be checked")
 split("prs issues runs",checks," ")
 for(i in checks)if(!scalar("$/checked/" checks[i],"number") || value("$/checked/" checks[i])!~/^(0|[1-9][0-9]*)$/)problem("invalid checked counts")
 split("credential_diagnostics capabilities operations pending_interaction results verdicts",arrays," ")
 for(i in arrays)if(containers["$/" arrays[i]]!="list")problem("missing typed report array")
 for(p in types)if(p~/^\$\/results\//)problem("read-only audit reported a write result")
 for(p in containers)if(p~/^\$\/results\//)problem("read-only audit reported a write result")
 for(p in capability_maps) {
  if(containers[p]!="map") {problem("invalid capability");continue}
  r=value(p "/rule");s=value(p "/subject");k=r SUBSEP s
  if(!(k in required) || seen_cap[k]++ || !scalar(p "/rule","string") || !scalar(p "/subject","string") ||
    !scalar(p "/capability","string") || value(p "/capability")!=required[k] ||
    !scalar(p "/principal","string") || value(p "/principal")!=principal ||
    !scalar(p "/status","string") || value(p "/status")!~/^(observed|missing|cannot-read|denied|transient|unsupported-token)$/ ||
    !scalar(p "/locator","string") || value(p "/locator")=="" || !stamp(p "/sampled_at") || value(p "/sampled_at")!=value("$/observed_at"))problem("capability coverage or identity mismatch")
  cap_status[k]=value(p "/status")
 }
 for(p in verdict_maps) {
  if(containers[p]!="map") {problem("invalid verdict");continue}
  r=value(p "/rule");s=value(p "/subject");k=r SUBSEP s
  v=value(p "/status")
  if(!(k in required) || seen_verdict[k]++ || !scalar(p "/rule","string") || !scalar(p "/subject","string") ||
    !scalar(p "/status","string") || v!~/^(pass|fail|blocked|not-applicable|exempt-with-record)$/ ||
    !scalar(p "/observed","string") || !scalar(p "/remedy","string"))problem("verdict coverage or identity mismatch")
  verdict[k]=v;remedy[k]=value(p "/remedy")
  if(v=="pass" && cap_status[k]!="observed")problem("unobserved capability claimed passing")
  counts[v]++
 }
 for(k in required)if(seen_cap[k]!=1 || seen_verdict[k]!=1)problem("a declared requirement is unmeasured")
 for(p in types)if(p~/^\$\/(capabilities|verdicts)\/[0-9]+$/)problem("non-object subject")
 for(p in types)if(p~/^\$\/pending_interaction\// || p~/^\$\/operations\//)pending=1
 for(p in containers)if(p~/^\$\/pending_interaction\// || p~/^\$\/operations\//)pending=1
 if(pending && !counts["fail"] && !counts["blocked"])problem("repair list contradicts passing capabilities")
 if(value("$/complete")!="true" && !counts["blocked"])problem("incomplete report has no blocked capability")
 expected=(value("$/complete")=="true" && !counts["fail"] && !counts["blocked"] && !pending)?0:1
 if(provider_status!=expected)problem("provider exit contradicts its report")
 if(value("$/complete")=="true" && counts["blocked"])problem("blocked verdict claimed complete")
 if(bad)exit 2
 rc=0;if(counts["fail"] || pending)rc=1;if(counts["blocked"] || value("$/complete")!="true")rc=2
 print "identity","scope","fleet-configuration-audit"
 print "identity","execution-authority","none"
 print "identity","adoption-readiness",(deferred_contracts>0?"incomplete":"not-asserted")
 print "identity","policy-code-sha256",identity["policy-version"]
 print "identity","source-revision",identity["source-revision"]
 print "identity","source-snapshot-sha256",identity["source-sha256"]
 print "identity","principal",principal
 print "identity","principal-id",value("$/principal/id")
 print "identity","credential-kind",value("$/principal/token_kind")
 for(i=1;i<=n;i++) {
  k=rules[i] SUBSEP subjects[i]
  print "result",rules[i],verdict[k],subjects[i],"Fleet:" cap_status[k],remedy[k]
 }
 if(pending && !counts["fail"] && !counts["blocked"])print "result","fleet-pending","blocked",identity["repository"],"unresolved repair or interaction","complete the scoped Fleet operation"
 print "identity","bridge-status",rc
 print "summary",identity["policy-version"],"remote",n,counts["pass"]+0,counts["fail"]+0,counts["exempt-with-record"]+0,counts["blocked"]+0,counts["not-applicable"]+0,deferred_contracts+0
}
