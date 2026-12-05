# platform: host-agnostic
# spec: tests/policy-build-step-parity-test.sh -- compare the required common launcher recipe and its actual Linux and macOS configuration tuples.
BEGIN {FS="\t"}
function parity_decode(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function parity_trim(text) {sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text);return text}
function parity_result(state,reason) {print state "\t" reason}
function parity_required(step, condition) {
 condition=value[step "/if"];gsub(/[ \t]/,"",condition)
 return (!((step "/if") in shape) || condition~/^(true|success\(\)|[$][{][{](true|success\(\))[}][}])$/) &&
  (!((step "/continue-on-error") in shape) || (type[step "/continue-on-error"]=="boolean" && value[step "/continue-on-error"]=="false"))
}
function parity_configurations( i,j,key,signature,linux,mac,name) {
 for(i=0;i<tuples;i++) {
  if(host[i]~/^ubuntu-[A-Za-z0-9_.-]+$/)linux++
  else if(host[i]~/^(macos|xcode)-[A-Za-z0-9_.-]+$/)mac++
 }
 if(!linux || !mac)return 0
 for(i=0;i<tuples;i++) {
  signature=""
  for(j=1;j<=fields;j++) {
   key=field[j]
   if(key==axis)continue
   name=field_type[i,key] " " tuple_value[i,key]
   signature=signature length(key) ":" key length(name) ":" name
  }
  if(host[i]~/^ubuntu-/)have_linux[signature]++
  else if(host[i]~/^(macos|xcode)-/)have_mac[signature]++
  else return -1
 }
 for(signature in have_linux)if(!(signature in have_mac))return -1
 for(signature in have_mac)if(!(signature in have_linux))return -1
 return 1
}
function parity_checkout(step, option) {
 if((step "/with/ref") in shape || (step "/with/repository") in shape || (step "/with/path") in shape)return 0
 for(option in shape)if(index(option,step "/with/")==1 && option!~/\/(fetch-depth|fetch-tags|persist-credentials|token|submodules|lfs)$/)return 0
 return 1
}
function parity_recipe(job, i,step,line,run,use,wanted,preset,lines,commands,j,n,k,count,kind,arg,parts,axis_path,position,checkout,install) {
 if(!parity_required(job))return "the paired build job has host-specific or optional execution"
 if("$/defaults/run" in shape || (job "/defaults/run") in shape)return "the paired build recipe requires the same checkout working directory"
 for(step in shape)if((index(step,job "/")==1 || index(step,"$/env/")==1) &&
    step!=job "/runs-on" && step!~/\/(name|strategy\/matrix)(\/|$)/ &&
    (value[step]~/runner[.]os|RUNNER_OS/ || index(value[step],"matrix." substr(axis,3) " ") ||
     index(value[step],"matrix." substr(axis,3) "}}")))return "the paired recipe uses host-specific inputs"
 for(i=0;((step=job "/steps/" i) in shape);i++) {
  use=tolower(value[step "/uses"]);run=value[step "/run"]
  if(!parity_required(step))return "the paired build sequence has a host-specific or optional step"
  if(use~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/) {
   if(checkout || install || !parity_checkout(step))return "the paired build recipe must bind a single checkout of the candidate source"
   checkout=1;continue
  }
  if(use~/^mavergreen\/shipyard\/\.github\/actions\/install@v1([.][0-9]+[.][0-9]+)?$/) {
   if(!checkout || install)return "the paired build recipe must install the shared tools from the same checkout"
   install=1;continue
  }
  if(use~/^actions\/cache@v[0-9]+([.][0-9]+)*$/ && checkout)continue
  if(use~/^actions\/upload-artifact@v[0-9]+([.][0-9]+)*$/ && position==3)continue
  if(!install || type[step "/run"]!="string" || value[step "/working-directory"]!~/^[.]?$/ || value[step "/shell"]!~/^(sh|bash)?$/)
   return "the paired job needs the shared build launchers after the shared installer"
  n=split(run,lines,"\n")
  for(j=1;j<=n;j++) {
   line=parity_trim(lines[j]);if(!length(line) || line~/^#|^set -e(u)?$/)continue
   count=split(line,commands,/&&/)
   for(k=1;k<=count;k++) {
    line=parity_trim(commands[k])
    if(line~/^shipyard-cmake[ \t]+--preset[ \t]+/) {kind="configure";sub(/^shipyard-cmake[ \t]+--preset[ \t]+/,"",line)}
    else if(line~/^shipyard-cmake[ \t]+--build[ \t]+--preset[ \t]+/) {kind="build";sub(/^shipyard-cmake[ \t]+--build[ \t]+--preset[ \t]+/,"",line)}
    else if(line~/^shipyard-ctest[ \t]+--preset[ \t]+/) {kind="test";sub(/^shipyard-ctest[ \t]+--preset[ \t]+/,"",line)}
    else return "the paired job must use the shared build launchers in a closed build recipe"
    wanted=(position==0?"configure":position==1?"build":position==2?"test":"")
    if(kind!=wanted)return "the paired recipe must configure, build and test in order"
    gsub(/[ \t]/,"",line)
    if(line~/^[$][{][{]matrix[.][A-Za-z_][A-Za-z0-9_-]*[}][}]$/) {
     axis_path="$/" substr(line,11,length(line)-12)
     for(arg=0;arg<tuples;arg++)if(field_type[arg,axis_path]!="string" || tuple_value[arg,axis_path]!~/^[A-Za-z0-9_.-]+$/)
      return "the common preset must resolve to the same literal build configurations"
    } else if(line!~/^[A-Za-z0-9_.-]+$/ || split(parity_trim(commands[k]),parts,/[ \t]+/)!=(kind=="build"?4:3))return "the paired recipe must name one literal or common matrix preset"
    if(position && preset!=line)return "configure, build and test must use the same preset"
    preset=line;position++
   }
  }
 }
 if(position!=3)return "the required shared install, configure, build and test recipe is incomplete"
 return ""
}
FILENAME==matrix_model {
 if($1=="tuple")tuples++
 if($1~/^(map|list|scalar)$/) {
  if(!($3 in seen_field)){seen_field[$3]=1;field[++fields]=$3}
  field_type[$2,$3]=($1=="scalar"?$4:$1);tuple_value[$2,$3]=parity_decode($5)
  if($3==axis && $4=="string")host[$2]=tuple_value[$2,$3]
 }
 next
}
$1~/^(map|list|scalar)$/ {node=parity_decode($2);shape[node]=$1;type[node]=$3;value[node]=parity_decode($4)}
END {
 job="$/jobs/" job_id
 if(shape[job "/steps"]!="list")exit 2
 supported=parity_configurations()
 if(!supported)exit
 if(supported<0)parity_result("fail","Linux and macOS must cover the same build configurations")
 else {
  finding=parity_recipe(job)
  if(length(finding))parity_result("fail",finding)
  else parity_result("pass","Linux and macOS use the same shared install, configure, build and test recipe")
 }
}
