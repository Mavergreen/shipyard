# platform: host-agnostic
# spec: tests/policy-shipyard-linux-jobs-test.sh -- reject active Mac runners and Mavericks steps in typed Shipyard workflow/action source.
BEGIN {FS="\t";OFS="\t"}
function result(verdict,subject,message,remedy) {
 print "result","shipyard-linux-jobs",verdict,subject,message,remedy
 if(verdict=="blocked")status=2
 if(verdict=="fail" && !status)status=1
}
function check_local(subject,locator, base) {
 if(locator!~/^[.]\//)return
 base=substr(locator,3)
 if(base~/^[.]github\/workflows\/[A-Za-z0-9_.-]+[.]ya?ml$/ && chosen[base]=="workflow")
  return
 if(chosen[base "/action.yml"]=="action" || chosen[base "/action.yaml"]=="action")
  return
 result("blocked",subject,"local workflow or action source is unavailable","track its supported local definition")
}
FILENAME==ARGV[1] {
 source[$2]=$1;chosen[$1]=$3;next
}
$1~/^(map|list|scalar)$/ {
 file=source[FILENAME]
 if(file=="") {bad=1;exit 2}
 path=$2;value[$2,file]=$4
 types[$2,file]=$3
 if(chosen[file]=="workflow" && path~/^[$]\/jobs\/[^\/]+$/) {
  if(path~/^[$]\/jobs\/[A-Za-z_][A-Za-z_0-9-]*$/ && $1=="map")jobs[file,path]=1
  else result("blocked",file,"a job has no supported identity or mapping","restore a complete named job")
 }
 if(path~/^[$]\/(jobs\/[^\/]+|runs)\/steps\/[0-9]+\/(uses|shell)$/) {
  locator=tolower($4);subject=file ":" path
  if(path~/\/uses$/) {
   if(locator~/^mavergreen\/mavericks-vm@[^[:space:]@]+$/)
    result("fail",subject,"a step boots the Mavericks VM","run installed acceptance on the maintainer box")
   check_local(subject,$4)
  } else if(locator~/^mavericks([[:space:]]|$)/)
   result("fail",subject,"a step selects the Mavericks shell","run installed acceptance on the maintainer box")
 }
}
END {
 if(bad)exit 2
 for(key in jobs) {
  split(key,parts,SUBSEP);file=parts[1];job=parts[2]
  subject=file ":" job
  locator=value[job "/uses",file]
  runner=tolower(value[job "/runs-on",file])
  count[file]++
  if(locator!="") {
   if(locator!~/^[.]\/[^[:space:]]+$/)
    result("blocked",subject,"a remote or dynamic reusable workflow cannot be proven Linux-only","use a tracked Linux-only workflow")
   else check_local(subject,locator)
  } else if(runner~/^(macos|windows)-/)
   result("fail",subject,"the job selects a non-Linux runner","use a hosted Linux runner")
  else if(types[job "/runs-on",file]!="string" || runner!~/^ubuntu-(latest|slim|[0-9]+[.][0-9]+(-arm)?)$/)
   result("blocked",subject,"the job has no supported literal Linux runner","use a supported hosted Linux runner label")
 }
 for(file in chosen) {
  if(chosen[file]=="workflow" && !count[file])
   result("blocked",file,"no job was available for inspection","restore the complete workflow")
 }
 if(!status)result("pass",".github","all tracked Shipyard job runners and local actions meet the Linux-only workflow contract","-")
 exit status
}
