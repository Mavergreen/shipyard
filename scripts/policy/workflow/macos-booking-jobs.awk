# platform: host-agnostic
# spec: tests/policy-macos-booking-test.sh -- identify exact potential hosted jobs through closed local reusable-workflow instances.
BEGIN {FS=OFS="\t"}
function walk(workflow,instance, i, j, k, subject) {
 for(i=1;i<=count[workflow];i++) {
  j=job[workflow,i];k=workflow SUBSEP j
  if(disabled[k])continue
  subject=instance "/" j
  if(opaque[k])incomplete=1
  else if(k in callee)walk(callee[k],subject)
  else if(runner[k]~/^macos-[a-z0-9]+([.-][a-z0-9]+)*$/)print entry "#" subject,runner[k]
  else if(runner[k]!~/^(ubuntu|windows)-[a-z0-9]+([.-][a-z0-9]+)*$/)incomplete=1
 }
}
$1=="call" {
 k=$2 SUBSEP $3
 if($4!="local" || (k in callee))incomplete=1
 else callee[k]=$5
}
$1=="node" {
 if($4!~/^[$]\/jobs\/[^\/]+($|\/)/)next
 depth=split($4,path,"/");j=path[3];k=$2 SUBSEP j
 if(j!~/^[A-Za-z_][A-Za-z0-9_-]*$/)incomplete=1
 if(depth==3 && $3=="map")job[$2,++count[$2]]=j
 if(depth!=4)next
 if(path[4]=="strategy")opaque[k]=1
 if(path[4]=="runs-on" && $3=="scalar" && $5=="string")runner[k]=$6
 if(path[4]=="if" && $3=="scalar" && (($5=="boolean" && $6=="false") ||
    ($5=="string" && ($6=="false" || $6=="${{ false }}"))))disabled[k]=1
}
END {
 walk(entry,"root")
 exit incomplete ? 2 : 0
}
