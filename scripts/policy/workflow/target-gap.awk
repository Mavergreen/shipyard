# platform: host-agnostic
# spec: tests/policy-target-gap-test.sh -- observe only typed jobs, VM actions, publisher calls and direct needs.
# spec: tests/check-family-conventions-5-test.sh -- retain the historical Check 29 job roles in legacy mode.
BEGIN {FS=OFS="\t";legacy=(rule=="legacy-check-29")}
$1~/^(scalar|map|list)$/ {kind[$2]=$1;type[$2]=$3;value[$2]=$4}
# spec: tests/check-family-conventions-5-test.sh -- a literal false condition cannot supply a VM acceptance role.
function disabled(node, path) {
 path=node "/if"
 return kind[path]=="scalar" && (type[path]=="boolean" || type[path]=="string") &&
        decode(value[path])~/^[[:space:]]*(false|[$][{][{][[:space:]]*false[[:space:]]*[}][}])[[:space:]]*$/
}
function tolerance(node, path) {
 path=node "/continue-on-error"
 return path in kind && !(type[path]=="boolean" && value[path]=="false")
}
function default_success(node, path) {
 path=node "/if"
 return !(path in kind) || (type[path]=="boolean" && value[path]=="true") ||
        (type[path]=="string" && value[path]~/^([$][{][{][[:space:]]*)?success\(\)([[:space:]]*[}][}])?$/)
}
function publisher_guard(job, cond,compact) {
 if(tolerance(job))return "bypasses"
 if(!((job "/if") in kind))return ""
 cond=value[job "/if"]
 inspection=1
 evaluate_expression(cond)
 inspection=0
 compact=cond;gsub(/[[:space:]]/,"",compact)
 if(!has_status || compact=="success()" || compact=="${{success()}}")return ""
 sub(/^[$][{][{]/,"",compact);sub(/[}][}]$/,"",compact)
 if(compact~/^(always|failure|cancelled)\(\)$/ || compact=="!success()")return "bypasses"
 return "opaque"
}
$1=="map" && $2~/^\$\/jobs\/[^\/]+$/ {
 split($2,path,"/");print "job",path[3];job[++jobs]=$2;next
}
$2~/^\$\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ {
 if($1!="scalar" || $3!="string")bad=1
 else if(tolower($4)~/^mavergreen\/mavericks-vm@[^@[:space:]]+$/ ||
         (legacy && tolower($4)~/^mavergreen\/mavericks-vm@/)) {
  step=$2;sub(/\/uses$/,"",step);guest[++guests]=step
 }
 next
}
$2~/^\$\/jobs\/[^\/]+\/uses$/ && $1=="scalar" && $3=="string" {
 split($2,path,"/")
 if(legacy) {
  if($4~/^[.]\/[.]github\/workflows\/[A-Za-z0-9_][A-Za-z0-9_.-]*[.]ya?ml$/) {
   if(ordinary_acceptance) {
    local_job[++local_count]=path[3]
    local_workflow[local_count]=substr($4,3)
   } else print "local",path[3],substr($4,3)
  }
  if(index($4,"publish-release.yml"))print "publisher",path[3]
 } else if(tolower($4)~/^(mavergreen\/shipyard\/\.github\/workflows\/publish-release[.]ya?ml@[^@[:space:]]+|[.]\/[.]github\/workflows\/publish-release[.]ya?ml)$/) {
  print "publisher",path[3];direct_publisher[path[3]]=1
 }
 next
}
$2~/^\$\/jobs\/[^\/]+\/needs(\/[0-9]+)?$/ {
 split($2,path,"/")
 if($1=="list" && path[5]=="")next
 if($1!="scalar" || $3!="string" || $4!~/^[A-Za-z_][A-Za-z_0-9-]*$/)bad=1
 else print "needs",path[3],$4
}
END {
 for(i=1;i<=local_count;i++)
  if(!disabled("$/jobs/" local_job[i]))print "local",local_job[i],local_workflow[i]
 for(i=1;i<=guests;i++) {
  split(guest[i],scope,"/")
  if(ordinary_acceptance && (disabled(guest[i]) || disabled("$/jobs/" scope[3])))continue
  if(rule!="target-required" || (!tolerance(guest[i]) && default_success(guest[i])))print "vm",scope[3]
 }
 if(rule=="target-required")for(i=1;i<=jobs;i++) {
  split(job[i],scope,"/");name=scope[3]
  if(tolerance(job[i]) || (callable && !default_success(job[i])))print "optional",name
  if(name in direct_publisher || name=="publish") {
   guard=publisher_guard(job[i])
   if(guard!="")print "publisher-" guard,name
  }
 }
 exit bad ? 2 : 0
}
