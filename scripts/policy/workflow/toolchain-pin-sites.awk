# platform: host-agnostic
# spec: tests/policy-toolchain-pins-test.sh -- select concrete installer inputs and earlier same-checkout release pin producers.
BEGIN {FS="\t";single=sprintf("%c",39);output_redirect=">> \"$GITHUB_OUTPUT\""}
function pin_decode(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function pin_compact(text) {gsub(/[ \t]/,"",text);return text}
function pin_trim(text) {sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text);return text}
function pin_required(step) {
 return (!((step "/if") in kind) || pin_compact(value[step "/if"])~/^(true|success\(\)|[$][{][{](true|success\(\))[}][}])$/) &&
        (!((step "/continue-on-error") in kind) || (type[step "/continue-on-error"]=="boolean" && value[step "/continue-on-error"]=="false"))
}
function pin_disabled(path) {
 return pin_compact(value[path "/if"])~/^(false|[$][{][{]false[}][}])$/
}
function pin_checkout(step, name) {
 if(!pin_required(step) ||
    ((step "/with/path") in kind && value[step "/with/path"]!=".") ||
    ((step "/with/ref") in kind && pin_compact(value[step "/with/ref"])!="${{github.sha}}") ||
    ((step "/with/repository") in kind && pin_compact(value[step "/with/repository"])!="${{github.repository}}"))return 0
 for(name in kind)if(index(name,step "/with/")==1 && name!~/\/(repository|ref|path|fetch-depth|fetch-tags|persist-credentials|token|submodules|lfs)$/)return 0
 return 1
}
function pin_root_shell(job,step) {
 return !("$/defaults/run" in kind) && !((job "/defaults/run") in kind) &&
  value[step "/working-directory"]~/^[.]?$/ && value[step "/shell"]~/^(sh|bash)?$/
}
function pin_producer(job,step,output, parts,n,i,line,prefix,separator,at,tail,selected,key,group,closed,program) {
 if(!pin_required(step) || !pin_root_shell(job,step) ||
    ("$/env/GITHUB_OUTPUT" in kind) || ((job "/env/GITHUB_OUTPUT") in kind) || ((step "/env/GITHUB_OUTPUT") in kind))return ""
 n=split(value[step "/run"],parts,"\n");prefix="echo \"";separator="=$(tr -d " single "[:space:]" single " < "
 for(i=1;i<=n;i++) {
  line=pin_trim(parts[i]);if(!length(line) || substr(line,1,1)=="#")continue
  if(!program && line~/^set -e(u)?$/)continue
  if(!program && substr(line,1,2)=="{ ") {group=1;line=substr(line,3)}
  program++
  if(closed || substr(line,1,length(prefix))!=prefix || !(at=index(line,separator)))return ""
  key=substr(line,length(prefix)+1,at-length(prefix)-1)
  line=substr(line,at+length(separator));at=index(line,")\"")
  if(!at || key!~/^[A-Za-z_][A-Za-z0-9_-]*$/)return ""
  tail=pin_trim(substr(line,at+2));line=substr(line,1,at-1)
  if(line!~/^components\/[A-Za-z0-9_-]+\/version$/)return ""
  if(group) {
   if(tail=="; } " output_redirect)closed=1
   else if(tail!="")return ""
  } else if(tail!=output_redirect)return ""
  if(key==output) {if(selected!="")return "";selected=line}
 }
 return (group && !closed)?"":selected
}
function pin_site(state,subject,product,file,reason) {
 print "pin\t" state "\t" subject "\t" product "\t" file "\t" reason
}
function pin_action(job,step,index_step,checkout, products,words,count,i,entry,product,expected,operand,parts,n,j,producer,location,actual) {
 products=value[step "/with/products"];gsub(/[$][{][{][ \t]*steps[.]/,"${{steps.",products);gsub(/[ \t]*[}][}]/,"}}",products)
 count=split(products,words,/[ \t\r\n]+/)
 for(i=1;i<=count;i++) {
  entry=words[i];split(entry,parts,"@");product=parts[1];expected=pin_product_path(product)
  if(expected=="")continue
  location=substr(job,8) "/steps/" index_step
  operand=substr(entry,length(product)+2)
  if(operand!~/[$]/) {
   pin_site("fail",location,product,expected,"the shared installer takes a literal toolchain release; use a tracked pin file")
   continue
  }
  if(operand!~/^[$][{][{]steps[.][A-Za-z_][A-Za-z0-9_-]*[.]outputs[.][A-Za-z_][A-Za-z0-9_-]*[}][}]$/ || !checkout) {
   pin_site("blocked",location,product,expected,"the installer operand is not bound to an earlier same-checkout pin reader")
   continue
  }
  n=split(substr(operand,4,length(operand)-5),parts,".");producer=""
  for(j=checkout;j<index_step;j++)if(value[job "/steps/" j "/id"]==parts[2]) {
   if(producer!="") {producer="";break}
   producer=job "/steps/" j
  }
  if(n!=4 || producer=="" || (actual=pin_producer(job,producer,parts[4]))=="") {
   pin_site("blocked",location,product,expected,"the installer operand is not bound to an earlier same-checkout pin reader")
  } else if(actual!=expected) {
   pin_site("fail",location,product,expected,"the shared installer reads a different pin file")
  } else pin_site("check",location,product,expected,"-")
 }
}
$1~/^(map|list|scalar)$/ {
 node=pin_decode($2);kind[node]=$1;type[node]=$3;value[node]=pin_decode($4);raw[node]=$4
 if(node~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*$/)jobs[++job_count]=node
}
END {
 if(kind["$/jobs"]!="map")exit 2
 for(job_index=1;job_index<=job_count;job_index++) {
  job=jobs[job_index];checkout=installed=0
  if(pin_disabled(job))continue
  for(i=0;((step=job "/steps/" i) in kind);i++) {
   use=tolower(value[step "/uses"])
   if(use~/^actions\/checkout@/ && value[step "/with/path"]~/^[.]?$/)checkout=pin_checkout(step)?i+1:0
   if(pin_disabled(step))continue
   if(use~/^mavergreen\/shipyard\/\.github\/actions\/install@v1([.][0-9]+[.][0-9]+)?$/ ||
      (self && use=="./.github/actions/install")) {
    pin_action(job,step,i,checkout)
    if(pin_required(step))installed=1
   }
   if(type[step "/run"]=="string") {
    location=substr(job,8) "/steps/" i
    available=installed && !("$/env/SHIPYARD_SCRIPTS" in kind) &&
     !((job "/env/SHIPYARD_SCRIPTS") in kind) && !((step "/env/SHIPYARD_SCRIPTS") in kind)
    print "shell\t" location "\t" (checkout && pin_root_shell(job,step)?1:0) "\t" available "\t" raw[step "/run"]
   }
  }
 }
}
