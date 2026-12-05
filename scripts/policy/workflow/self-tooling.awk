# platform: host-agnostic
# spec: tests/policy-self-tooling-test.sh -- publication and scanning consume the source tested in the release workflow.
BEGIN{FS="\t"}
function reject(message) {violation=1;print message > "/dev/stderr";exit 1}
function is_expr(text,name) {
 if(text!~/^\$[{][{].*[}][}]$/)return 0
 sub(/^\$[{][{][ \t]*/,"",text);sub(/[ \t]*[}][}]$/,"",text)
 return text==name
}
function successful_only(condition, i) {
 if(condition=="")return 1
 for(i in references)delete references[i]
 reference_count=0;inspection=1;evaluate_expression(condition);inspection=0
 return !has_status || condition=="success()" || is_expr(condition,"success()")
}
function unconditional(condition) {
 return condition=="" || condition=="true" || condition=="success()" ||
        is_expr(condition,"true") || is_expr(condition,"success()")
}
function required_job_step(source,path) {
 return !((source SUBSEP path "/continue-on-error") in kind) ||
        (type[source,path "/continue-on-error"]=="boolean" && value[source,path "/continue-on-error"]=="false")
}
function checkout_uses(source,path) {return tolower(value[source,path "/uses"])~/^actions\/checkout@[^ \t]+$/}
function same_commit_checkout(source, i,path,count) {
 for(i=0;i<paths[source];i++) {
  path=nodes[source,i]
  if(value[source,path]!=".shipyard" || path!~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/with\/path$/)continue
  sub(/\/with\/path$/,"",path);count++
  if(!checkout_uses(source,path) || tolower(value[source,path "/with/repository"])!="mavergreen/shipyard" ||
     !is_expr(value[source,path "/with/ref"],"inputs.shipyard-ref") ||
     !unconditional(value[source,path "/if"]) || !required_job_step(source,path))
   reject(source " must check out the Shipyard tooling at the caller's tested commit")
 }
 if(count!=1)reject(source " needs one concrete checkout of the requested Shipyard ref")
}
function direct_need(source,path,target, i) {
 if(kind[source,path]=="scalar")return value[source,path]==target
 for(i=0;(source SUBSEP path "/" i) in kind;i++)if(value[source,path "/" i]==target)return 1
 return 0
}
function strict_linux(source, i,path,parts,job,checkout,j,step) {
 for(i=0;i<paths[source];i++) {
  path=nodes[source,i]
  if(path!~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/run$/ || value[source,path]!="sh scripts/run-repo-tests.sh --strict-host")continue
  split(path,parts,"/");job="$/jobs/" parts[3]
  sub(/\/run$/,"",path)
  if(!required_job_step(source,path) || !required_job_step(source,job) ||
     !unconditional(value[source,path "/if"]) || !unconditional(value[source,job "/if"]) ||
     value[source,job "/runs-on"]!~/^ubuntu-/ || (source SUBSEP "$/defaults/run") in kind ||
     (source SUBSEP job "/defaults/run") in kind || value[source,path "/working-directory"]!~/^[.]?$/ ||
     value[source,path "/shell"]!~/^(bash|sh)?$/)
   reject("the strict caller test suite must be required on the Linux workflow")
  for(j=0;j<parts[5]+0;j++) {
   step=job "/steps/" j
   if(!checkout_uses(source,step))continue
   if(!unconditional(value[source,step "/if"]) || !required_job_step(source,step) ||
      ((source SUBSEP step "/with/sparse-checkout") in kind) ||
      ((source SUBSEP step "/with/repository") in kind && !is_expr(value[source,step "/with/repository"],"github.repository")) ||
      ((source SUBSEP step "/with/ref") in kind && !is_expr(value[source,step "/with/ref"],"github.sha")) ||
      ((source SUBSEP step "/with/path") in kind && value[source,step "/with/path"]!="."))
    reject("Linux must test the caller's checkout at the release commit")
   checkout++;strict_checkout=j;strict_job=job
  }
 }
 if(checkout!=1)reject("the Linux workflow needs a required strict test of the release checkout")
}
# spec: tests/policy-self-policy-test.sh -- both required gates use the same checkout as the strict host suite.
function checkout_gates(source, i,step,run,role,native,legacy) {
 for(i=0;(source SUBSEP strict_job "/steps/" i) in kind;i++) {
  step=strict_job "/steps/" i;run=value[source,step "/run"]
  role=""
  if(run~/^(sh|\/bin\/sh)[ \t]+scripts\/policy-check[.]sh([ \t]+--root[ \t]+[.])?([ \t]+--kind[ \t]+product)?$/)role="native"
  if(run~/^(sh|\/bin\/sh)[ \t]+scripts\/check-family-conventions[.]sh([ \t]+--require-native-renovate-counter)?$/)role="legacy"
  if(role=="")continue
  if(i<=strict_checkout || !unconditional(value[source,step "/if"]) ||
     !required_job_step(source,step) || value[source,step "/working-directory"]!~/^[.]?$/ ||
     value[source,step "/shell"]!~/^(sh|bash)?$/)
   reject("the checkout policy and legacy gates must be required on the same release checkout")
  if(role=="native")native++
  if(role=="legacy")legacy++
 }
 if(native!=1)reject("the required Linux job must call the checkout policy from this source")
 if(legacy!=1)reject("the required Linux job must call the legacy family conventions gate from this source")
}
FILENAME==manifest {
 if($1=="workflow")model_source[bundle "/" $5]=$2
 if($1=="call") {
  if($2==release && $5~/\/(publish-release|scan-for-key)[.]yml@/)reject("release tooling must use its own local workflows at the tested commit")
  if($4!="local")unavailable_call=1
  if($2==release && $4=="local") {if(call[$5]!="")repeated[$5]=1;call[$5]=$3}
 }
 next
}
$1~/^(map|list|scalar)$/ {
 source=model_source[FILENAME]
 if(source=="")fail("the release workflow model is outside the verified closure")
 path=decode($2);kind[source,path]=$1;type[source,path]=$3;value[source,path]=decode($4)
 nodes[source,paths[source]++]=path
}
END {
 if(violation)exit 1
 if(failed)exit 2
 publish=".github/workflows/publish-release.yml";scan=".github/workflows/scan-for-key.yml";linux=".github/workflows/linux-host.yml"
 if(call[publish]=="" || call[scan]=="" || call[linux]=="" || repeated[publish] || repeated[scan] || repeated[linux])
  reject("the release must reach unique local publisher, scanner and Linux test calls")
 if(unavailable_call)fail("unresolved reusable workflow could change the release tooling graph")
 pub_job="$/jobs/" call[publish];scan_job="$/jobs/" call[scan];linux_job="$/jobs/" call[linux]
 if(!is_expr(value[release,pub_job "/with/shipyard-ref"],"github.sha") ||
    !is_expr(value[release,scan_job "/with/shipyard-ref"],"github.sha"))
  reject("publication and scanning must both receive the tested github.sha")
 if(!direct_need(release,pub_job "/needs",call[linux]) ||
    !direct_need(release,pub_job "/needs",call[scan]) ||
    !successful_only(value[release,pub_job "/if"]) ||
    !unconditional(value[release,linux_job "/if"]) || !required_job_step(release,linux_job))
  reject("publication must wait for the required strict Linux and scan jobs to succeed")
 same_commit_checkout(publish)
 same_commit_checkout(scan)
 strict_linux(linux)
 if(contract=="self-policy-tested") {
  checkout_gates(linux)
  print call[linux] "\tpublication requires both checkout gates from the same tested source"
  exit
 }
 print call[publish] "\tlocal publisher checks out the tested commit"
 print call[scan] "\tlocal scanner checks out the tested commit"
 print call[linux] "\tpublication requires the same-commit strict Linux suite"
}
