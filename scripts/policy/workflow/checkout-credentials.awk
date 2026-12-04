# platform: host-agnostic
# spec: tests/policy-checkout-credentials-test.sh -- inspect actual action uses and typed inputs, excluding comments and shell prose.
BEGIN{FS="\t"}
function verdict(status,line,reason) {print status "\t" line "\t" reason;observed++}
$1~/^(map|list|scalar)$/ {
 kind[$2]=$1
 if($1=="scalar") {type[$2]=$3;value[$2]=$4}
 if($2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ || $2~/^[$]\/runs\/steps\/[0-9]+\/uses$/) {
  uses[count++]=$2
  lines[$2]=$NF
 }
}
END {
 for(i=0;i<count;i++) {
  path=uses[i];line=lines[path]
  if(kind[path]!="scalar" || type[path]!="string" || value[path]=="" || index(value[path],"${{")) {
   verdict("blocked",line,"action selection is not one literal action")
   continue
  }
  if(tolower(value[path])!~/^actions\/checkout(@|$)/)continue
  if(tolower(value[path])!~/^actions\/checkout@[a-z0-9_.\/-]+$/) {
   verdict("blocked",line,"checkout action reference is unsupported")
   continue
  }
  step=path;sub(/\/uses$/,"",step)
  with=step "/with";credential=with "/persist-credentials"
  if((with in kind) && kind[with]!="map")verdict("blocked",line,"checkout inputs must be a mapping")
  else if(!(credential in kind))verdict("fail",line,"checkout uses default credential persistence")
  else if(kind[credential]!="scalar" || type[credential]!~/^(string|boolean)$/ || tolower(value[credential])!~/^(true|false)$/)
   verdict("blocked",line,"checkout credential persistence requires a literal boolean value")
  else if(tolower(value[credential])=="false")verdict("pass",line,"checkout explicitly disables credential persistence")
  else verdict("fail",line,"checkout explicitly persists credentials")
 }
 if(!observed)verdict("not-applicable",0,"no checkout actions in this source model")
}
