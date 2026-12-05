# platform: host-agnostic
# spec: tests/policy-pr-approval-request-test.sh -- bind the proposed PR branch, unique literal producer, and configured Actions source.
BEGIN {FS=OFS="\t"}
mode=="intent" {
 if(NR==1) {if(NF!=2 || $1!="schema" || $2!="shipyard-pr-approval-intent/v1")bad=1;next}
 if(final)bad=1
 if($1=="end") {if(NF!=2 || $2!="7")bad=1;final=1;next}
 if(NF!=3 || $1!="identity" || $2!~/^(repository|base-revision|revision|sampled-at|head-ref|workflow|reason)$/ ||
    $3=="" || $3~/[\001-\037\177]/ || ($2 in intent))bad=1
 intent[$2]=$3;identities++
 next
}
mode=="model" {
 if($2=="$/on") {
  on_kind=$1
  if($1=="scalar") {
   events++
   if($3!="string" || $4!="pull_request")other_events++
  }
 }
 if($2~/^[$]\/on\/[^\/]+$/) {
  events++
  if(on_kind=="list" && ($1!="scalar" || $3!="string" || $4!="pull_request"))other_events++
  if(on_kind=="map" && $2!="$/on/pull_request")other_events++
 }
 if($2~/^[$]\/jobs\/[^\/]+\/name$/) {
  if($1!="scalar" || $3!="string" || index($4,"${{"))pending_name=1
  if($4==context) {
   matches++
   if($2=="$/jobs/required/name")selected_gate++
  }
 }
 next
}
mode=="checks" && $1=="scalar" {
 if($2=="$/repository_id" && $3=="number" && ("x" $4)==("x" repository_id))repository_matched++
 if($2~/^[$]\/legacy\/checks\/[0-9]+\/context$/ || $2~/^[$]\/rules\/[0-9]+\/parameters\/required_status_checks\/[0-9]+\/context$/) {
  key=$2;sub(/\/context$/,"",key);check_name[key]=$4
 }
 if($2~/^[$]\/legacy\/checks\/[0-9]+\/app_id$/ || $2~/^[$]\/rules\/[0-9]+\/parameters\/required_status_checks\/[0-9]+\/integration_id$/) {
  key=$2;sub(/\/(app_id|integration_id)$/,"",key)
  if($3=="number")check_app[key]=$4
 }
 if($2~/^[$]\/rules\/[0-9]+\/type$/ && $4=="merge_queue")merge_queue=1
}
END {
 if(mode=="intent") {
  if(bad || !final || identities!=7 || intent["repository"]!=repository ||
     ("x" intent["base-revision"])!=("x" base) || ("x" intent["revision"])!=("x" revision) ||
     ("x" intent["sampled-at"])!=("x" sampled) || intent["head-ref"]!~/^refs\/heads\/[A-Za-z0-9._\/-]+$/ ||
     intent["head-ref"]=="refs/heads/main" || intent["workflow"]!~/^[.]github\/workflows\/[A-Za-z0-9._-]+[.](yml|yaml)$/ ||
     intent["reason"]!~/[^ ]/)exit 2
  print intent["head-ref"],intent["workflow"],intent["reason"]
 } else if(mode=="model") {
  if(pending_name)exit 2
  if(selected)exit !(events==1 && !other_events && matches==1 && selected_gate==1)
  exit matches!=0
 } else if(mode=="checks") {
  for(key in check_name)if(check_name[key]==context) {
   if(check_app[key]!="15368")bad=1
   candidates++
  }
  exit !(repository_matched==1 && !merge_queue && candidates && !bad)
 } else exit 2
}
