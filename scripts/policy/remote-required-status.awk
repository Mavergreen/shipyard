# platform: host-agnostic
# spec: tests/policy-remote-contract-test.sh -- compare exact source contexts with complete classic and active ruleset metadata.
BEGIN {
 FS="\t"
 if(empty_revision!="")returning_absence=1
 else if(expected_file=="")needed["ingredients-settled"]=1
 else {
  while((read_status=(getline expected < expected_file))>0) {
   if(expected=="" || expected~/[\001-\037\177]/ || needed[expected]++)bad=1
   expected_count++
  }
  close(expected_file)
  if(read_status<0 || !expected_count)bad=1
 }
}
function status_context(kind, type, value) {
 if(kind!="scalar" || type!="string" || value=="")bad=1
 gsub(/%09/,"\t",value);gsub(/%0A/,"\n",value);gsub(/%0D/,"\r",value);gsub(/%25/,"%",value)
 if(value~/[\001-\037\177]/)bad=1
 return value
}
$2=="$" && $1=="map" {root++}
$2=="$/schema" && $1=="scalar" && $3=="string" && $4=="github-required-check-metadata/v1" {schema++}
$2=="$/repository_id" && $1=="scalar" && $3=="number" && $4~/^[1-9][0-9]*$/ {repo++}
$2=="$/branch" && $1=="scalar" && $3=="string" && $4=="main" {branch++}
$2=="$/legacy" && $1=="map" {legacy++}
$2=="$/legacy/strict" && $1=="scalar" && $3=="boolean" {strict++}
$2=="$/legacy/contexts" && $1=="list" {classic_contexts++}
$2=="$/legacy/checks" && $1=="list" {classic_checks++}
$2=="$/rules" && $1=="list" {rules++}
$2=="$/producer_evidence" && $1=="map" {producer++}
$2=="$/producer_evidence/scope" && $1=="scalar" && $3=="string" && $4=="selected-main-source" {source_scope++}
$2=="$/producer_evidence/state" && $1=="scalar" && $3=="string" && $4=="source-current" {source_current++}
$2=="$/producer_evidence/revision" && $1=="scalar" && $3=="string" && $4==empty_revision {source_matches++}
$2=="$/producer_evidence/jobs" && $1=="list" {job_list++}
$2~/^\$\/producer_evidence\/jobs\/[0-9]+$/ {job_count++}
$2~/^\$\/legacy\/contexts\/[0-9]+$/ {effective[status_context($1,$3,$4)]=1}
$2~/^\$\/legacy\/checks\/[0-9]+$/ {
 if($1!="map")bad=1
 classic_rows[$2]=1
}
$2~/^\$\/legacy\/checks\/[0-9]+\/context$/ {
 effective[status_context($1,$3,$4)]=1
 key=$2;sub(/\/context$/, "", key);classic_found[key]++
}
$2~/^\$\/rules\/[0-9]+$/ {
 if($1!="map")bad=1
 rule_rows[$2]=1
}
$2~/^\$\/rules\/[0-9]+\/type$/ {
 if($1!="scalar" || $3!="string" || $4!~/^[a-z][a-z0-9_]*$/)bad=1
 key=$2;sub(/\/type$/, "", key);rule_type[key]=$4
}
$2~/^\$\/rules\/[0-9]+\/parameters\/required_status_checks$/ {
 if($1!="list")bad=1
 key=$2;sub(/\/parameters\/.*$/, "", key);rule_checks[key]++
}
$2~/^\$\/rules\/[0-9]+\/parameters\/required_status_checks\/[0-9]+$/ {
 if($1!="map")bad=1
 rule_check_rows[$2]=1
}
$2~/^\$\/rules\/[0-9]+\/parameters\/required_status_checks\/[0-9]+\/context$/ {
 key=$2;sub(/\/context$/, "", key);rule_found[key]++
 rule_context[key]=status_context($1,$3,$4)
}
END {
 if(root!=1 || schema!=1 || repo!=1 || branch!=1 || legacy!=1 || strict!=1 || classic_contexts!=1 || classic_checks!=1 || rules!=1)bad=1
 for(key in classic_rows)if(classic_found[key]!=1)bad=1
 for(key in rule_rows)if(rule_type[key]=="" || (rule_type[key]=="required_status_checks" && rule_checks[key]!=1))bad=1
 for(key in rule_check_rows) {
  if(rule_found[key]!=1)bad=1
  rule=key;sub(/\/parameters\/.*$/, "", rule)
  if(rule_type[rule]=="required_status_checks")effective[rule_context[key]]=1
 }
 if(bad)exit 2
 if(returning_absence) {
  if(producer!=1 || source_scope!=1 || source_current!=1 ||
     source_matches!=1 || job_list!=1 || job_count) {print "unbound";exit}
  for(key in rule_type)if(rule_type[key]=="required_status_checks") {print "present";exit}
  for(context in effective) {print "present";exit}
  print "absent";exit
 }
 for(context in needed)if(!(context in effective))missing=1
 print missing?"absent":"present"
}
