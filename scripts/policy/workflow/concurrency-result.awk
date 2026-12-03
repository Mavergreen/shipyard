# platform: host-agnostic
# spec: tests/policy-workflow-concurrency-test.sh -- exact source/case coverage and process status are checked independently of the property producer.
BEGIN {FS="\t"}
function bad(message) {print "workflow-concurrency-result: " message > "/dev/stderr";invalid=1}
FILENAME==ARGV[1] {
 if(FNR==1) {if(NF!=2 || $1!="schema" || $2!="shipyard-concurrency-cases/v1")bad("unknown catalog");next}
 if(catalog_done)bad("catalog data after completion")
 if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2!=catalog_rows)bad("catalog completion mismatch");catalog_done=1;next}
 catalog_rows++
 if($1=="identity") {if(NF!=3 || $2!~/^(source-sha256|model-sha256)$/ || catalog_ids[$2]++ || length($3)!=64 || $3!~/^[a-f0-9]+$/)bad("invalid catalog identity");catalog_value[$2]=$3}
 else if($1=="case") {if(NF!=2 || $2!~/^[a-z][a-z0-9_]*$/ || expected[$2]++)bad("invalid catalog case");cases++}
 else bad("unknown catalog record")
 next
}
FILENAME==ARGV[2] {
 if(FNR==1) {if(NF!=2 || $1!="schema" || $2!="shipyard-policy/v1")bad("unknown result");next}
 if(done)bad("result data after completion")
 if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2!=rows)bad("result completion mismatch");done=1;next}
 rows++
 if($1=="identity") {
  if(NF!=3 || ids[$2]++)bad("invalid result identity")
  if($2=="scope") {if($3!="workflow-concurrency")bad("wrong result scope")}
  else if($2~/^(source-sha256|model-sha256)$/) {if($3!=catalog_value[$2])bad("result belongs to different source/model")}
  else if($2=="case-catalog-sha256") {if($3!=catalog_hash)bad("result belongs to different cases")}
  else bad("unknown result identity")
 } else if($1=="result") {
  if(NF!=6 || $2!="release-concurrency" || $3!~/^(pass|fail)$/ || !($4 in expected) || seen[$4]++)bad("unexpected or repeated queue verdict")
  if($3=="fail")failed=1
 } else bad("unknown result record")
}
END {
 if(!catalog_done || cases<3 || catalog_ids["source-sha256"]!=1 || catalog_ids["model-sha256"]!=1 || !expected["pull_request"] || !expected["push"] || !expected["workflow_dispatch"])bad("incomplete catalog")
 for(event in expected)if(seen[event]!=1)bad("missing queue case: " event)
 if(!done || ids["scope"]!=1 || ids["source-sha256"]!=1 || ids["model-sha256"]!=1 || ids["case-catalog-sha256"]!=1)bad("incomplete result identities")
 if(expected_exit!~/^[01]$/ || expected_exit!=(failed?1:0))bad("process/verdict status mismatch")
 exit invalid?2:0
}
