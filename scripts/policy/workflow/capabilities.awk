# platform: host-agnostic
# spec: tests/policy-workflow-capabilities-test.sh -- derive named family dependencies from typed uses and native expression references, never comments or arbitrary shell tokens.
BEGIN {FS="\t"}
function inspect_templates(text, start,end,part,i,ref) {
 while((start=index(text,"${{"))>0) {
  text=substr(text,start+3);end=template_end(text);part=substr(text,1,end-1)
  for(i in references)delete references[i];reference_count=0
  inspection=1;evaluate_expression(part);inspection=0
  for(i=0;i<reference_count;i++) {
   ref=reference_order[i]
   if(ref=="secrets" || ref=="secrets/*")fail("dynamic secret selection needs an explicit capability contract")
   if(ref=="secrets/sparkle_private_key")signing=1
   if(ref=="secrets/pins_bot_private_key")pins_key=1
  }
  text=substr(text,end+2)
 }
}
function direct(path,reference, id) {
 if(kinds[path]!="scalar" || types_model[path]!="string")return 0
 inspection=1;id=template_value(value_model[path]);inspection=0
 return expression_calls==0 && expression_operations==0 && reference_path[id]==reference
}
$1~/^(map|list|scalar)$/ {
 path=decode($2);kinds[path]=$1;types_model[path]=$3;value_model[path]=decode($4);paths[n++] = path
}
END {
 if(failed)exit 2
 if(stage=="topology") {
  for(i=0;i<n;i++) {
   path=paths[i]
   if(path=="$/on" && kinds[path]=="scalar" && types_model[path]=="string" && value_model[path]!="workflow_call")entry_event=1
   if(path~/^\$\/on\/[0-9]+$/ && kinds[path]=="scalar" && types_model[path]=="string" && value_model[path]!="workflow_call")entry_event=1
   if(kinds["$/on"]=="map" && path~/^\$\/on\/[^\/]+$/ && path!="$/on/workflow_call")entry_event=1
  }
  print entry_event?"entry":"library";exit
 }
 for(i=0;i<n;i++) {
  path=paths[i]
  if(kinds[path]=="scalar" && types_model[path]=="string")inspect_templates(value_model[path])
  if(path!~/^\$\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ || kinds[path]!="scalar" || types_model[path]!="string")continue
  locator=tolower(value_model[path])
  if(locator~/^mavergreen\/mavericks-vm@[^[:space:]@]+$/)vm=1
  if(locator~/^actions\/create-github-app-token@[^[:space:]@]+$/) {
   parent=path;sub(/\/uses$/,"",parent)
   if(direct(parent "/with/private-key","secrets/pins_bot_private_key")) {
    if(!direct(parent "/with/client-id","vars/pins_bot_client_id") && !direct(parent "/with/app-id","vars/pins_bot_app_id"))fail("pins-bot key requires its registered App identity binding")
    pins=1
   }
  }
 }
 if(pins_key && !pins)fail("pins-bot key use has no registered App token producer binding")
 if(signing)print "requirement\tgithub-secret-eligibility\torganization"
 if(pins)print "requirement\tgithub-app-access\tmavergreen-pins-bot"
 if(vm)print "requirement\tgithub-package-access\tmavericks-vm-images:write"
}
