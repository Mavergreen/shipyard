# platform: host-agnostic
# spec: tests/policy-script-location-test.sh -- only a required shared installer establishes the helper export in this job.
BEGIN {FS="\t"}
function compact(text) {gsub(/[ \t\r\n]/,"",text);return text}
function goes_after_success(step,condition) {
 condition=value[step "/if"]
 if(condition=="")return 1
 inspection=1;evaluate_expression(condition);inspection=0
 condition=compact(condition)
 return !has_status || condition=="success()" || condition=="${{success()}}"
}
function required_setup(step, condition) {
 condition=compact(value[step "/if"])
 return (condition=="" || condition=="success()" || condition=="${{success()}}") &&
  (!(step "/continue-on-error" in kind) ||
   (type[step "/continue-on-error"]=="boolean" && value[step "/continue-on-error"]=="false"))
}
function setting_location(step,job,field, operand) {
 operand=step "/" field
 if(operand in kind)return value[operand]
 operand=job "/defaults/run/" field
 if(operand in kind)return value[operand]
 return value["$/defaults/run/" field]
}
function known_checkout(step, ref,repo,path) {
 ref=compact(value[step "/with/ref"]);repo=compact(value[step "/with/repository"]);path=value[step "/with/path"]
 return required_setup(step) && (ref=="" || ref=="${{github.sha}}") &&
  (repo=="" || repo=="${{github.repository}}") && (path=="" || path==".")
}
function replaces_export(body, lines,n,i,line,queued,group) {
 n=split(body,lines,"\n")
 for(i=1;i<=n;i++) {
  line=lines[i];sub(/^[ \t]+/,"",line);sub(/[ \t]+$/,"",line)
  if(line~/^#/)continue
  if(line~/^[{]([ \t]|$)/) {group=1;queued=0}
  if(line~/^[{]?[ \t]*(echo|printf)[ \t]/ && line~/["\047]SHIPYARD_SCRIPTS=/) {
   if(line~/>>[ \t]+"?[$](GITHUB_ENV|[{]GITHUB_ENV[}])"?$/)return 1
   if(group)queued=1
  }
  if(line~/^}/) {
   if(queued && line~/^}[ \t]*>>[ \t]+"?[$](GITHUB_ENV|[{]GITHUB_ENV[}])"?$/)return 1
   queued=group=0
  }
 }
 return 0
}
function job_locations(job,path,i,step,target,actual,ref,checked_out,installed,body,shell,cwd,shadow,mode) {
 path="$/jobs/" job
 for(i=0;(path "/steps/" i) in kind;i++) {
  step=path "/steps/" i;actual=value[step "/uses"];target=tolower(actual)
  ref=substr(actual,index(actual,"@")+1)
  if(target~/^actions\/checkout@/ && ref~/^v[0-9]+([.][0-9]+)*$/ && value[step "/with/path"]~/^([.])?$/)
   checked_out=known_checkout(step)
  if(target~/^mavergreen\/shipyard\/[.]github\/actions\/install@/ && actual~/\/[.]github\/actions\/install@/ &&
     ref~/^v1([.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*))?$/)
   installed=required_setup(step)
  if(actual=="./.github/actions/install")installed=(checked_out && ENVIRON["SHIPYARD_LOCAL_INSTALL"]=="1" && required_setup(step))
  body=value[step "/run"];if(body=="")continue
  shell=setting_location(step,path,"shell")
  if(shell~/^(python|pwsh|powershell|cmd)([ \t]|$)/)continue
  cwd=setting_location(step,path,"working-directory")
  shadow=("$/env/SHIPYARD_SCRIPTS" in kind) || (path "/env/SHIPYARD_SCRIPTS" in kind) ||
   (step "/env/SHIPYARD_SCRIPTS" in kind)
  mode=(shadow?"overridden":(installed && goes_after_success(step)?"installed":"unbound"))
  if(shell!="" && shell!~/^(sh|bash|dash|ksh|zsh)([ \t]|$)/)mode="unsupported"
  gsub(/[$][{][{][ \t]*env[.]SHIPYARD_SCRIPTS[ \t]*[}][}]/,"$SHIPYARD_SCRIPTS",body)
  print job "\t" i "\t" (checked_out && (cwd=="" || cwd=="." || compact(cwd)=="${{github.workspace}}")?1:0) "\t" mode "\t" enc(body)
  if(replaces_export(body))installed=0
 }
}
$1~/^(map|list|scalar)$/ {
 path=decode($2);kind[path]=$1;type[path]=$3;value[path]=decode($4)
 if(path~/^[$]\/jobs\/[A-Za-z_][A-Za-z_0-9-]*$/ && $1=="map")jobs[++n]=substr(path,8)
}
END {
 if(failed)exit 2
 if(source_kind=="composite" && value["$/runs/using"]=="composite") {
  for(i=0;("$/runs/steps/" i) in kind;i++) {
   step="$/runs/steps/" i
   shell=value[step "/shell"];body=value[step "/run"]
   if(body!="" && shell~/^(sh|bash|dash|ksh|zsh)([ \t]|$)/)
    print "composite\t" i "\t0\tunbound\t" enc(body)
  }
 } else for(i=1;i<=n;i++)job_locations(jobs[i])
}
