# platform: host-agnostic
# spec: tests/policy-target-bin-evidence-test.sh -- compare caller-trusted execution receipts with the complete freshly measured package plan.
function hash(value) {return length(value)==64 && value!~/[^a-f0-9]/}
BEGIN {
  tool["recaulk-config"]=config_log
  tool["recaulk-materialize"]=materialize_log
  nhost=split("runtime-os runtime-os-version runtime-kernel runtime-process-arch runtime-hardware-arch",host," ")
  for(i=1;i<=nhost;i++)required_host[host[i]]=1
  for(name in tool) {
    status_key["target-bin-" name "-exit"]=name
    log_key["target-bin-" name "-output-sha256"]=name
  }
}
FILENAME==ARGV[1] {
  if($1=="identity")plan[$2]=$3
  next
}
$1=="schema" || $1=="end" {next}
$1=="identity" {
  key=$2
  if(seen[key]++)bad=1
  if(key in plan) {if(plan[key]!=$3)bad=1}
  else if(key in required_host)host_fact[key]=$3
  else if(key in status_key) {
    if($3!~/^(0|[1-9][0-9]*)$/ || $3>255)bad=1
    statuses[status_key[key]]=$3
  } else if(key in log_key) {
    if(!hash($3))bad=1
    logs[log_key[key]]=$3
  } else bad=1
  next
}
$1=="result" {
  name=substr($4,5)
  if($2!="target-executables" || $4!~/^bin\// || !(name in tool) || name in verdict)bad=1
  if($3!~/^(pass|fail)$/)bad=1
  verdict[name]=$3
  next
}
{bad=1}
END {
  for(key in plan)if(seen[key]!=1)bad=1
  for(i=1;i<=nhost;i++)if(seen[host[i]]!=1)bad=1
  for(name in tool) {
    if(!(name in verdict) || !(name in statuses) || !(name in logs))bad=1
    passed=(statuses[name]=="0" && logs[name]==tool[name])
    if((verdict[name]=="pass")!=passed)bad=1
    if(!passed)failed=1
  }
  if(bad)exit 2
  for(i=1;i<=nhost;i++)printf "%s%s",host_fact[host[i]],(i==nhost ? "\n" : "\t")
  exit failed ? 1 : 0
}
