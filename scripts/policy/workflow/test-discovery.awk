# platform: host-agnostic
# spec: tests/policy-workflow-test-discovery-test.sh -- consider only complete runnable commands, excluding selective or tolerated checks.
BEGIN {FS="\t"}
function required(path, guard,tolerate) {
 guard=value[path "/if"]
 tolerate=value[path "/continue-on-error"]
 return (guard=="" || guard=="true" || guard=="${{ true }}") &&
        (tolerate=="" || tolerate=="false" || tolerate=="${{ false }}")
}
function setting(job,step,key) {
 if((step "/" key) in value)return value[step "/" key]
 if((job "/defaults/run/" key) in value)return value[job "/defaults/run/" key]
 return value["$/defaults/run/" key]
}
function discovery(body, parts, size, i, line, command, strict, origin) {
 gsub(/%0A/,"\n",body);size=split(body,parts,"\n")
 for(i=1;i<=size;i++) {
  line=parts[i];sub(/^[[:blank:]]+/,"",line);sub(/[[:blank:]]+$/,"",line)
  if(line=="" || line~/^#/ || (command=="" && line=="set -eu"))continue
  if(command!="")return ""
  command=line
 }
 if(command~/^ctest --(preset|test-dir) [A-Za-z0-9_.\/-]+( --output-on-failure)?$/)
  return "CTest driver, configured suite discovery"
 if(!sub(/^(\/bin\/)?sh[[:blank:]]+/,"",command))return ""
 strict=sub(/[[:blank:]]+--strict-host$/,"",command)
 if(command~/^"[$](SHIPYARD_SCRIPTS|[{]SHIPYARD_SCRIPTS[}])\/run-repo-tests[.]sh"$/)origin="installed shared runner"
 else if(command~/^([.]\/)?scripts\/run-repo-tests[.]sh$/)origin="checkout-local shared runner"
 else return ""
 return origin (strict ? ", strict host discovery" : ", shell discovery")
}
$1~/^(map|list|scalar)$/ {
 value[$2]=$4
 if($1=="scalar" && $3=="string" && $2~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/steps\/[0-9]+\/run$/)runs[++count]=$2
}
END {
 for(i=1;i<=count;i++) {
  step=runs[i];sub(/\/run$/,"",step)
  job=step;sub(/\/steps\/[0-9]+$/,"",job)
  if(!((job "/runs-on") in value) || !required(job) || !required(step))continue
  cwd=setting(job,step,"working-directory")
  if(cwd!="" && cwd!="." && cwd!="./" && cwd!="${{ github.workspace }}")continue
  shell=setting(job,step,"shell")
  if(shell!="" && shell!="sh" && shell!="bash")continue
  route=discovery(value[runs[i]])
  if(route=="")continue
  subject=step;sub(/^[$]\/jobs\//,"",subject);sub(/\/steps\//,"/",subject)
  print "result\tworkflow-test-discovery\tpass\t" subject "\t" route "\t-"
 }
}
