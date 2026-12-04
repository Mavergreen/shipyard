# platform: host-agnostic
# spec: tests/policy-remote-contract-test.sh -- only exact complete classic or active ruleset contexts satisfy the opted-in status.
BEGIN {FS="\t"}
function status_context(kind, type, value) {
 if(kind!="scalar" || type!="string" || value=="")bad=1
 return value=="ingredients-settled"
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
$2~/^\$\/legacy\/contexts\/[0-9]+$/ {if(status_context($1,$3,$4))present=1}
$2~/^\$\/legacy\/checks\/[0-9]+$/ {
 if($1!="map")bad=1
 classic_rows[$2]=1
}
$2~/^\$\/legacy\/checks\/[0-9]+\/context$/ {
 if(status_context($1,$3,$4))present=1
 key=$2;sub(/\/context$/, "", key);classic_found[key]++
}
$2~/^\$\/rules\/[0-9]+$/ {
 if($1!="map")bad=1
 rule_rows[$2]=1
}
$2~/^\$\/rules\/[0-9]+\/type$/ {
 if($1!="scalar" || $3!="string" || $4=="")bad=1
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
 if(status_context($1,$3,$4))rule_has_target[key]=1
}
END {
 if(root!=1 || schema!=1 || repo!=1 || branch!=1 || legacy!=1 || strict!=1 || classic_contexts!=1 || classic_checks!=1 || rules!=1)bad=1
 for(key in classic_rows)if(classic_found[key]!=1)bad=1
 for(key in rule_rows)if(rule_type[key]=="" || (rule_type[key]=="required_status_checks" && rule_checks[key]!=1))bad=1
 for(key in rule_check_rows) {
  if(rule_found[key]!=1)bad=1
  rule=key;sub(/\/parameters\/.*$/, "", rule)
  if(rule_type[rule]=="required_status_checks" && rule_has_target[key])present=1
 }
 if(bad)exit 2
 print present?"present":"absent"
}
