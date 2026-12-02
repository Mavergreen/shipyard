# platform: host-agnostic
# spec: tests/policy-workflow-applicable-test.sh -- truncated, duplicated or structurally impossible models are not evidence.
BEGIN {FS="\t"}
function fail(message) {print "structured-model: " FNR ": " message > "/dev/stderr";bad=1}
function field(s,t) {t=s;gsub(/%25|%09|%0A|%0D/,"",t);return t !~ /%|[\r\001-\010\013\014\016-\037]/}
NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-structured/v1")fail("unsupported schema");next}
{
 if(done) {fail("data after completion");next}
 if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2!=count)fail("wrong completion count");done=1;next}
 count++;for(j=1;j<=NF;j++)if(!field($j))fail("invalid codec field")
 if($1=="identity") {
  if(NF!=3 || ids[$2]++)fail("invalid identity")
  if($2=="source-sha256" && (length($3)!=64 || $3!~/^[0-9a-f]+$/))fail("invalid source digest")
  if($2=="format" && $3!~/^(json|yaml)$/)fail("unsupported source format")
  if($2!~/^(source-file|source-sha256|source-revision|format)$/)fail("unknown identity")
  next
 }
 if($1!~/^(map|list|scalar)$/) {fail("unknown node type");next}
 if(($1=="scalar" && NF!=5) || ($1!="scalar" && NF!=3))fail("invalid node shape")
 if($NF!~/^[1-9][0-9]*$/)fail("invalid source line")
 path=$2;if(nodes[path]++)fail("duplicate node")
 if(path!="$" && path!~/^\$\//)fail("invalid node path")
 parent=path;sub(/\/[^\/]*$/,"",parent)
 if(path!="$") {
  if(kinds[parent]!~/^(map|list)$/)fail("missing container parent")
  if(kinds[parent]=="list") {index_value=substr(path,length(parent)+2);if(index_value!~/^(0|[1-9][0-9]*)$/ || index_value!=items[parent]++)fail("noncontiguous list")}
 }
 kinds[path]=$1
 if($1=="scalar") {
  if($3!~/^(string|number|boolean|null)$/)fail("unsupported scalar type")
  if($3=="boolean" && $4!~/^(true|false)$/)fail("invalid boolean")
  if($3=="null" && $4!="null")fail("invalid null")
 }
}
END {if(!done || !ids["source-file"] || !ids["source-sha256"] || !ids["format"] || !nodes["$"])fail("incomplete model");exit bad?2:0}
