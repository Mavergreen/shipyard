# platform: host-agnostic
# spec: tests/policy-archive-source-order-test.sh -- select the required package step and its exact archive-and-package upload.
BEGIN {FS="\t";OFS="\t"}
function reject(status,message) {print message > "/dev/stderr";exit status}
function required(node, condition) {
 condition=value[node "/if"];gsub(/[ \t]/,"",condition)
 return (condition=="" || condition=="success()" || condition=="${{success()}}") &&
        (!(node "/continue-on-error" in kind) || value[node "/continue-on-error"]=="false")
}
function has_need(job,dependency, n) {
 if(value[job "/needs"]==dependency)return 1
 for(n=0;(job "/needs/" n) in kind;n++)if(value[job "/needs/" n]==dependency)return 1
 return 0
}
function job_of(step) {sub(/\/steps\/[0-9]+$/,"",step);return step}
function step_number(step) {sub(/^.*\//,"",step);return step+0}
function at_root(step, job) {
 job=job_of(step)
 return value[step "/working-directory"] ~ /^[.]?$/ &&
        value[job "/defaults/run/working-directory"] ~ /^[.]?$/ &&
        value["$/defaults/run/working-directory"] ~ /^[.]?$/ &&
        value[step "/shell"] ~ /^(bash|sh)?$/ &&
        value[job "/defaults/run/shell"] ~ /^(bash|sh)?$/ &&
        value["$/defaults/run/shell"] ~ /^(bash|sh)?$/
}
$1~/^(map|list|scalar)$/ {kind[$2]=$1;value[$2]=$4}
$1=="scalar" && $2~/^[$]\/jobs\/[^\/]+\/uses$/ &&
 $4~/^Mavergreen\/shipyard\/[.]github\/workflows\/publish-release[.]ya?ml@[A-Za-z0-9._-]+$/ {
 publisher=$2;sub(/\/uses$/,"",publisher);publishers++
}
$1=="scalar" && $2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ &&
 $4~/^Mavergreen\/shipyard\/[.]github\/actions\/install@[A-Za-z0-9._-]+$/ {
 step=$2;sub(/\/uses$/,"",step);installs[++ni]=step
}
$1=="scalar" && $2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ &&
 tolower($4)~/^actions\/checkout@v[4-9]([.][0-9]+)*$/ {
 step=$2;sub(/\/uses$/,"",step);checkouts[++nc]=step
}
$1=="scalar" && $2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ &&
 tolower($4)~/^actions\/upload-artifact@v[4-9]([.][0-9]+)*$/ {
 step=$2;sub(/\/uses$/,"",step);uploads[++nu]=step
}
$1=="scalar" && $2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/run$/ && index($4,"packaging/build-pkg.sh") {
 step=$2;sub(/\/run$/,"",step);recipes[++nr]=step
}
END {
 if(publishers!=1)reject(2,"expected one supported shared publisher")
 name=value[publisher "/with/artifact"];product=value[publisher "/with/product"]
 if(name!~/^[A-Za-z0-9_.-]+$/ || product!~/^[a-z][a-z0-9-]*$/)
  reject(2,"publisher package identity is unresolved")
 if(value[publisher "/with/version"]!="${{ needs.version-check.outputs.version }}" ||
    value["$/jobs/version-check/outputs/version"]=="")
  reject(1,"the selected publisher must use the package recipe's version")
 condition=value[publisher "/if"];gsub(/[ \t]/,"",condition)
 if((publisher "/continue-on-error" in kind) && value[publisher "/continue-on-error"]!="false")
  reject(2,"the selected publisher can hide a failed publish")
 if(!required(publisher) && condition!="needs.version-check.outputs.publish=='yes'" &&
    condition!="${{needs.version-check.outputs.publish=='yes'}}")
   reject(2,"the publisher's success condition is unresolved")
 for(i=1;i<=nu;i++) {
  step=uploads[i];selected_name=value[step "/with/name"]
  if(index(selected_name,"$"))reject(2,"an upload can shadow the package artifact identity")
  if(selected_name==name){upload=step;matches++}
 }
 if(matches!=1)reject(1,"the publisher must consume one named archive and package upload")
 job=job_of(upload);job_name=job;sub(/^.*\//,"",job_name)
 if(!has_need(publisher,job_name) || !has_need(job,"version-check"))
  reject(1,"the shared publisher must depend on the package job and its version")
 if(!required(upload) || !required(job) || (job "/strategy/matrix" in kind) ||
    value[upload "/with/if-no-files-found"]!="error" ||
    value[upload "/with/overwrite"] !~ /^(false)?$/)
  reject(2,"the selected upload does not have a supported required producer")
 np=split(value[upload "/with/path"],paths,/%0A/)
 for(i=1;i<=np;i++) {
  path=paths[i];sub(/^[.]\//,"",path)
  if(path=="dist" || path=="dist/*")archives=packages=1
  else if(path=="dist/*.pkg")packages=1
  else if(path=="dist/*-macos-*.tar.gz")archives=1
  else if(path!="" && path!~/^dist\/[A-Za-z0-9._*\/-]+$/)
   reject(2,"the selected upload path is not supported")
 }
 if(!archives || !packages)reject(1,"the selected upload must carry the archive and package")
 for(i=1;i<=nr;i++) {
  step=recipes[i]
  if(job_of(step)==job && step_number(step)<step_number(upload)){
   recipe=step;selected_recipes++
  }
 }
 if(selected_recipes!=1 || !required(recipe) || !at_root(recipe))
  reject(1,"one required rooted recipe must precede the archive and package upload")
 if((recipe "/env/SHIPYARD" in kind) || (recipe "/env/SHIPYARD_SCRIPTS" in kind) ||
    (job "/env/SHIPYARD" in kind) || (job "/env/SHIPYARD_SCRIPTS" in kind) ||
    ("$/env/SHIPYARD" in kind) || ("$/env/SHIPYARD_SCRIPTS" in kind))
  reject(2,"the package recipe's Shipyard environment is overridden")
 for(i=1;i<=ni;i++)
  if(job_of(installs[i])==job && step_number(installs[i])<step_number(recipe) && required(installs[i])){
   install=installs[i];selected_installs++
  }
 if(selected_installs!=1)reject(1,"the package job must install the shared helpers before running its recipe")
 for(i=1;i<=nc;i++) {
  checkout=checkouts[i]
  if(job_of(checkout)!=job || step_number(checkout)>=step_number(recipe))continue
  if(step_number(checkout)>=step_number(install) || !required(checkout) ||
     (checkout "/with/repository" in kind) || (checkout "/with/ref" in kind) ||
     (checkout "/with/path" in kind))
   reject(2,"the package recipe's checkout does not have supported source identity")
  selected_checkouts++
 }
 if(selected_checkouts!=1)reject(1,"the package job must check out this source before installing the shared helpers")
 count=split(value[recipe "/run"],lines,/%0A/)
 for(i=1;i<=count;i++) {
  line=lines[i]
  if(line=="")continue
  selected[++n]=line
 }
 if(selected[1]!="set -eu" ||
    selected[2]!="pkg=\"$(sh packaging/build-pkg.sh \"$APP\" \"$PREFIX\" \"${{ needs.version-check.outputs.version }}\" dist)\"" ||
    (selected[3]!="[ -f \"$pkg\" ] || exit 1" &&
     selected[3]!="[ -f \"$pkg\" ] || { echo \"::error::build-pkg.sh did not print a package\"; exit 1; }") ||
    !(n==3 || (n==4 && selected[4]=="echo \"PKG=$pkg\" >> \"$GITHUB_ENV\"")))
  reject(2,"unsupported shell flow in the selected package invocation")
 print product,recipe,upload,publisher
}
