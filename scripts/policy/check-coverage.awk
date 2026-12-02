# platform: host-agnostic
# spec: tests/policy-check-coverage-test.sh -- complete successful evidence must match every context, current head and configured App.
BEGIN {FS="\t"}
function refuse(message) {print "check-coverage: " message > "/dev/stderr";bad=1;exit 2}
function require(path,kind) {if(K[path]!=kind)refuse("missing/invalid " path)}
function string_field(path) {require(path,"scalar");if(T[path]!="string" || V[path]=="")refuse("invalid string " path);return V[path]}
function app(path) {require(path,"scalar");if(T[path]=="null")return "any";if(T[path]!="number" || V[path]!~/^[1-9][0-9]*$/)refuse("invalid App identity");return V[path]}
function count(path, n) {require(path,"list");n=0;while((path "/" n) in K)n++;return n}
$1~/^(map|list|scalar)$/ {K[$2]=$1;T[$2]=$3;V[$2]=$4;paths[++total]=$2}
END {
 if(bad)exit 2
 require("$","map");head=string_field("$/head_sha");require("$/complete","scalar")
 if(T["$/complete"]!="boolean" || V["$/complete"]!="true")refuse("incomplete evidence")
 nr=count("$/required");nc=count("$/checks");ns=count("$/statuses")
 if(!nr)refuse("required contexts unavailable")
 for(i=1;i<=total;i++) {
  p=paths[i]
  if(p=="$" || p~/^\$\/(head_sha|complete|required|checks|statuses)$/)continue
  if(p~/^\$\/required\/[0-9]+(\/(name|app_id))?$/ || p~/^\$\/checks\/[0-9]+(\/(name|head_sha|app_id|status|conclusion))?$/ || p~/^\$\/statuses\/[0-9]+(\/(context|state))?$/)continue
  refuse("unknown evidence field")
 }
 for(i=0;i<nc;i++) {
  p="$/checks/" i;require(p,"map");cn[i]=string_field(p "/name");ch[i]=string_field(p "/head_sha");ca[i]=app(p "/app_id");cs[i]=string_field(p "/status")
  require(p "/conclusion","scalar");if(T[p "/conclusion"]!~/^(string|null)$/)refuse("invalid check conclusion");cc[i]=V[p "/conclusion"]
 }
 for(i=0;i<ns;i++) {p="$/statuses/" i;require(p,"map");sn[i]=string_field(p "/context");ss[i]=string_field(p "/state");if(status_seen[sn[i]]++)refuse("statuses must be latest per context")}
 for(i=0;i<nr;i++) {
  p="$/required/" i;require(p,"map");name=string_field(p "/name");identity=app(p "/app_id");found=0;failed=0
  for(j=0;j<nc;j++)if(cn[j]==name && ch[j]==head && (identity=="any" || identity==ca[j])) {found=1;if(cs[j]!="completed" || cc[j]!="success")failed=1}
  if(identity=="any")for(j=0;j<ns;j++)if(sn[j]==name) {found=1;if(ss[j]!="success")failed=1}
  if(!found || failed)violation=1
 }
 print "schema\tshipyard-check-coverage/v1"
 print "identity\tinput-sha256\t" input_sha
 print "coverage\t" (violation?"fail":"pass") "\t" (violation?"required-current-head-success-missing":"required-contexts-successful")
 print "end\t2"
 exit violation?1:0
}
