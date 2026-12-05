# platform: host-agnostic
# spec: tests/policy-derived-upstream-test.sh -- read the same-checkout workflow steps that can derive a product pin or configure CMake.
BEGIN {FS="\t"}
function derive_step_decode(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function derive_trim_step(text) {sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text);return text}
function derive_step_expression(text) {
 text=derive_trim_step(text)
 if(text~/^[$][{][{].*[}][}]$/)return derive_trim_step(substr(text,4,length(text)-5))
 return ""
}
function derive_unconditional(step, condition) {
 condition=derive_trim_step(value[step "/if"])
 return condition=="" || condition=="true" || condition=="success()" ||
  derive_step_expression(condition)=="true" || derive_step_expression(condition)=="success()"
}
function derive_required(step) {
 return derive_unconditional(step) && (!(step "/continue-on-error" in kind) ||
  (type[step "/continue-on-error"]=="boolean" && value[step "/continue-on-error"]=="false"))
}
function derive_disabled(step, condition) {
 condition=derive_trim_step(value[step "/if"])
 return condition=="false" || derive_step_expression(condition)=="false"
}
function derive_setting(step,job,key, result) {
 result=value[step "/" key]
 if(result=="")result=value[job "/defaults/run/" key]
 if(result=="")result=value["$/defaults/run/" key]
 return result
}
function derive_checkout(step, ref,repo,cwd) {
 ref=value[step "/with/ref"];repo=value[step "/with/repository"];cwd=value[step "/with/path"]
 return derive_required(step) && (ref=="" || derive_step_expression(ref)=="github.sha") &&
  (repo=="" || derive_step_expression(repo)=="github.repository") && (cwd=="" || cwd==".") &&
  !(step "/with/sparse-checkout" in kind)
}
$1~/^(map|list|scalar)$/ {
 path=derive_step_decode($2);kind[path]=$1;type[path]=$3;value[path]=derive_step_decode($4);raw[path]=$4
 if(path~/^[$]\/jobs\/[^\/]+$/ && $1=="map")jobs[++job_count]=path
}
END {
 for(i=1;i<=job_count;i++) {
  job=jobs[i]
  if(derive_disabled(job))continue
  print "job\t" substr(job,8)
  for(j=0;(job "/steps/" j) in kind;j++) {
   step=job "/steps/" j
   if(derive_disabled(step))continue
   if(tolower(value[step "/uses"])~/^actions\/checkout@/) {
    print "checkout\t" j "\t" (derive_checkout(step)?"same":"different")
    continue
   }
   if(type[step "/run"]!="string")continue
   cwd=derive_setting(step,job,"working-directory")
   shell=derive_setting(step,job,"shell")
   print "run\t" j "\t" (derive_required(step)?"required":"optional") "\t" \
    ((cwd=="" || cwd=="." || derive_step_expression(cwd)=="github.workspace")?"root":"unknown") "\t" \
    (shell~/^(sh|bash|dash)?$/?"shell":"unknown") "\t" raw[step "/run"]
  }
 }
}
