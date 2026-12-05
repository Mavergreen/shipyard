# platform: host-agnostic
# spec: tests/policy-guest-suite-workflow-test.sh -- bind a copied shared runner to the same job's typed Mavericks VM step.
BEGIN {FS=OFS="\t"}
$1~/^(map|list|scalar)$/ {
 value[$2]=$4;kind[$2]=$1
 if($1=="scalar" && $2~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/steps\/[0-9]+\/uses$/ &&
    tolower($4)~/^mavergreen\/mavericks-vm@v1([.][0-9]+[.][0-9]+)?$/) vm[++guests]=$2
}
function emit(verdict,subject,detail,remedy) {
 print "result","target-suites",verdict,subject,detail,remedy
 if(verdict=="blocked")status=2
 else if(verdict=="fail" && !status)status=1
}
function required(node,guard) {
 guard=value[node "/if"];gsub(/[[:space:]]/,"",guard)
 return (guard=="" || guard=="true" || guard=="${{true}}" || guard=="success()" || guard=="${{success()}}") &&
        (!((node "/continue-on-error") in kind) || value[node "/continue-on-error"]=="false")
}
function setting(job,step,key) {
 if((step "/" key) in kind)return value[step "/" key]
 if((job "/defaults/run/" key) in kind)return value[job "/defaults/run/" key]
 return value["$/defaults/run/" key]
}
function copy_environment_is_shared(job, step, variables, n,i) {
 n=split("SHIPYARD_SCRIPTS PATH ENV BASH_ENV",variables," ")
 for(i=1;i<=n;i++)if(("$/env/" variables[i]) in kind || (job "/env/" variables[i]) in kind ||
                    (step "/env/" variables[i]) in kind)return 0
 return 1
}
function host_copy(body) {
 gsub(/%0A/,"\n",body)
 sub(/^[[:space:]]*set -eu\n/,"",body)
 sub(/^[[:space:]]+/,"",body);sub(/[[:space:]]+$/,"",body)
 return body=="cp -R \"$SHIPYARD_SCRIPTS\" .shipyard-scripts"
}
function checkout(job,limit, j,step,ref,repo,dir,uses) {
 for(j=0;j<limit;j++) {
  step=job "/steps/" j
  uses=tolower(value[step "/uses"])
  if(uses!~/^actions\/checkout@v[0-9]+([.][0-9]+[.][0-9]+)?$/)continue
  ref=value[step "/with/ref"];repo=value[step "/with/repository"];dir=value[step "/with/path"]
  gsub(/[[:space:]]/,"",ref);gsub(/[[:space:]]/,"",repo)
  if(required(step) && (ref=="" || ref=="${{github.sha}}") &&
     (repo=="" || repo=="${{github.repository}}") && (dir=="" || dir=="."))return 1
 }
 return 0
}
function supported_guest(body, lines,n,i,line,runner,smoke) {
 gsub(/%0A/,"\n",body)
 gsub(/\\[[:blank:]]*\n[[:blank:]]*/," ",body)
 n=split(body,lines,"\n")
 for(i=1;i<=n;i++) {
  line=lines[i];sub(/^[[:blank:]]+/,"",line);sub(/[[:blank:]]+$/,"",line)
  if(line=="" || substr(line,1,1)=="#")continue
  gsub(/[[:blank:]]+/," ",line)
  if(runner)return 0
  if(line~/^(\/usr\/local\/bin\/guest-macosx-aqua \/usr\/bin\/env )?SHIPYARD_SCRIPTS="[$]PWD\/[.]shipyard-scripts" (\/bin\/)?sh [.]shipyard-scripts\/run-repo-tests[.]sh$/) {
   if(smoke)return 0
   runner=1;continue
  }
  if(line=="set -eu" || line=="sw_vers")continue
  if(line~/^sudo -n true \|\| [{] echo "[^"$`]+"; exit 1; [}]$/)continue
  if(line~/^sudo installer -pkg "dist\/[A-Za-z0-9_.-]+-[$][A-Za-z_][A-Za-z0-9_]*[.]pkg" -target \/$/)continue
  if(line~/^(\/usr\/local\/bin\/guest-macosx-aqua )?(\/bin\/)?sh tests\/[A-Za-z0-9_.-]+[.]sh$/)continue
  if(line~/^status=0; sh tests\/[A-Za-z0-9_.-]+[.]sh \|\| status=[$][?]$/ && !smoke) {smoke=1;continue}
  if(line~/^\[ "[$]status" -eq 0 \] \|\| [{] echo "[A-Za-z0-9 $._(),:=-]+"; exit 1; [}]$/ && smoke) {smoke=0;continue}
  return 0
 }
 return runner && !smoke
}
END {
 for(i=1;i<=guests;i++) {
  step=vm[i];sub(/\/uses$/,"",step)
  job=step;sub(/\/steps\/[0-9]+$/,"",job)
  split(step,fields,"/");position=fields[5]+0
  subject=fields[3] "/" position
  body=value[step "/with/run"]
  copy=job "/steps/" (position-1);install=job "/steps/" (position-2)
  dir=setting(job,copy,"working-directory");shell=setting(job,copy,"shell")
  if(index(body,"run-repo-tests.sh")==0)
   emit("fail",subject,"the Mavericks step has no shared whole-suite command","run the copied shared test runner inside the guest")
  else if(!required(step) || !required(copy) || !required(install) ||
          !checkout(job,position-2) || !host_copy(value[copy "/run"]) || !copy_environment_is_shared(job,copy) ||
          (dir!="" && dir!="." && dir!="./") || (shell!="" && shell!="sh" && shell!="bash") ||
          tolower(value[install "/uses"])!~/^mavergreen\/shipyard\/[.]github\/actions\/install@v1([.][0-9]+[.][0-9]+)?$/)
   emit("fail",subject,"the guest runner is missing a required same-job checkout, shared install or workspace copy","copy the installed scripts into the workspace immediately before the guest step")
  else if(!supported_guest(body))
   emit("blocked",subject,"guest shell flow cannot establish mandatory shared test execution","use the copied runner as a required final guest command")
  else emit("pass",subject,"the required guest step runs the copied shared whole-suite runner","-")
 }
 if(!guests)emit("not-applicable","workflow","no supported Mavericks VM step was observed","-")
 exit status+0
}
