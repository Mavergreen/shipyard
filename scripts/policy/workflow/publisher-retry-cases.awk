# platform: host-agnostic
# spec: tests/policy-publisher-retry-test.sh -- derive retry scenarios from the actual source-located typed publisher model.
BEGIN {FS="\t"}
function reject(status, message) {print message > "/dev/stderr";exit status}
function compact(value) {gsub(/[ \t]/,"",value);return value}
function valid_cleanup(path,final, text,lines,i,count,command,deletes,sleeps,ends,node) {
 if(kind[path "/run"]!="scalar" || type[path "/run"]!="string")return 0
 if(compact(value[path "/env/GH_TOKEN"])!="${{github.token}}" ||
    compact(value[path "/env/REPO"])!="${{github.repository}}" ||
    compact(value[path "/env/VER"])!=tag_expression)return 0
 for(node in kind)
  if(index(node,path "/env/")==1 && node!=path "/env/GH_TOKEN" && node!=path "/env/REPO" && node!=path "/env/VER")return 0
 if((path "/continue-on-error") in kind &&
    (type[path "/continue-on-error"]!="boolean" || value[path "/continue-on-error"]!="false"))return 0
 if((path "/shell") in kind && value[path "/shell"]!~/^(bash|sh)$/)return 0
 if((path "/working-directory") in kind && value[path "/working-directory"]!=".")return 0
 text=value[path "/run"];gsub(/%09/,"\t",text)
 count=split(text,lines,"%0A")
 for(i=1;i<=count;i++) {
  command=lines[i];sub(/^[ \t]*/,"",command);sub(/[ \t]*$/,"",command)
  if(command=="" || command~/^#/)continue
  if(ends)return 0
  if(command=="set -eu" && !deletes)continue
  if(command=="sh .shipyard/scripts/delete-draft-release.sh \"$REPO\" \"$VER\"") {deletes++;continue}
  if(command~/^sleep [1-9][0-9]*$/ && deletes==1 && !final) {sleeps++;continue}
  if(command=="exit 1" && deletes==1 && final) {ends++;continue}
  if(command~/^echo "::(warning|error)::[^"`\\]*"$/) {
   sub(/\$VER/,"",command)
   if(command!~/\$/)continue
  }
  return 0
 }
 return deletes==1 && (final ? ends==1 && sleeps==0 : ends==0 && sleeps==1)
}
function same_inputs(left,right, node,suffix) {
 for(node in kind) {
  if(index(node,left "/with/")==1) {
   suffix=substr(node,length(left)+1)
   if(kind[node]!=kind[right suffix] || type[node]!=type[right suffix] || value[node]!=value[right suffix])return 0
  } else if(index(node,right "/with/")==1) {
   suffix=substr(node,length(right)+1)
   if(!(left suffix in kind))return 0
  }
 }
 return 1
}
function publisher_token( i,path,node,events,value_permissions,env_key,n,keys,credential) {
 if(kind[job_path "/permissions"]!="map" || value[job_path "/permissions/contents"]!="write")
  reject(1,"the release job needs explicit contents write authority")
 for(node in kind) {
  if(node~/^[$]\/on\/[^\/]+$/)events++
  if(index(node,job_path "/permissions/")==1 && node!=job_path "/permissions/contents") {
   value_permissions=value[node]
   if(type[node]!="string" || value_permissions!~/^(read|none)$/)
    reject(1,"the release job has unrelated write authority")
  }
 }
 if(!((kind["$/on"]=="map" && ("$/on/workflow_call" in kind) && events==1) ||
      (kind["$/on"]=="scalar" && value["$/on"]=="workflow_call") ||
      (kind["$/on"]=="list" && events==1 && value["$/on/0"]=="workflow_call")))
  reject(1,"the shared publisher must require a workflow caller")
 if(!attempts)reject(1,"no shared release action selects the publishing token")
 for(i=0;i<steps;i++) {
  path=prefix "/" i
  if(tolower(value[path "/uses"])!~/^actions\/checkout@/)continue
  credential=path "/with/persist-credentials"
  if(kind[credential]!="scalar" || type[credential]!~/^(string|boolean)$/ || tolower(value[credential])!="false")
   reject(1,"a read-only checkout must disable credential persistence in the write-capable job")
 }
 n=split("INPUT_TOKEN GITHUB_TOKEN GH_TOKEN",keys," ")
 for(i=1;i<=attempts;i++) {
  path=prefix "/" attempt[i]
  if(type[path "/with/token"]!="string" || compact(value[path "/with/token"])!="${{github.token}}")
   reject(1,"each release attempt must use the job GitHub token")
  if((path "/with/repository") in kind && compact(value[path "/with/repository"])!="${{github.repository}}")
   reject(1,"the release attempt must target its caller repository")
  for(env_key=1;env_key<=n;env_key++) {
   credential=path "/env/" keys[env_key]
   if(credential in kind && compact(value[credential])!="${{github.token}}")
    reject(1,"release action environment must use the same job GitHub token")
  }
 }
 for(i=1;i<=attempts;i++)print job "/" attempt[i]
}
function scenario(name, pattern,failed_early, i,outcome,expected,slot) {
 if(cases++)printf ",\n"
 printf "{\"name\":\"%s\",\"context\":{\"inputs\":{\"final-byte-replay-artifact\":\"\"}},\"outcomes\":{\"%s\":\"%s\"},",name,job,(pattern~/f$/ || failed_early)?"failure":"success"
 printf "\"outputs\":{},\"cancelled\":false,\"step_outputs\":{},\"step_outcomes\":{\"%s\":[",job
 for(i=0;i<steps;i++) {
  if(i)printf ","
  slot=i-first+1
  expected=slot<1?(failed_early && i==0?"f":"s"):substr(pattern,slot,1)
  outcome=(expected=="f"?"failure":expected=="x"?"skipped":"success")
  printf "\"%s\"", (expected=="f"?"failure":"success")
  if(slot>=1)print name "\t" job "\t" i "\t" outcome >> expectations
 }
 printf "]}}"
}
$1~/^(map|list|scalar)$/ {
 kind[$2]=$1;type[$2]=$3
 if($1=="scalar")value[$2]=$4
 if($2~/^[$]\/jobs\/[A-Za-z_][A-Za-z_0-9-]*$/) {job_path=$2;jobs++}
}
END {
 if(jobs!=1 || kind[job_path]!="map")reject(2,"publisher retry analysis needs one concrete publisher job")
 if(("$/defaults/run" in kind) || (job_path "/defaults/run" in kind))reject(2,"publisher retry analysis needs the standard runner shell defaults")
 job=substr(job_path,8)
 prefix=job_path "/steps";if(kind[prefix]!="list")reject(2,"publisher job has no step list")
 steps=0
 while((prefix "/" steps) in kind) {
  path=prefix "/" steps
  if(tolower(value[path "/uses"])~/^softprops\/action-gh-release@[^ \t]+$/)attempt[++attempts]=steps
  steps++
 }
 if(check=="release-token-scoped-tag") {publisher_token();exit 0}
 if(check=="version-rechecked") {publisher_version();exit 0}
 if(check=="existing-tag-refused") {publisher_tag();exit 0}
 if(check=="release-assets-complete" || check=="notes-only-declared") {publisher_assets();exit 0}
 if(attempts!=3)reject(1,"the publisher requires exactly three release attempts")
 first=attempt[1];base=prefix "/" first
 if(first<1 || attempt[2]!=first+2 || attempt[3]!=first+4 || steps!=first+6)
  reject(1,"each retry needs its own preceding cleanup and the failed publisher needs final cleanup")
 tag_expression=compact(value[base "/with/tag_name"])
 if(tag_expression!="${{inputs.version}}")reject(1,"the first publisher must use the declared release tag")
 for(i=1;i<=3;i++) {
  path=prefix "/" attempt[i]
  if(kind[path "/with"]!="map" || value[path "/uses"]!=value[base "/uses"] || !same_inputs(base,path))
   reject(1,"all attempts must use identical release action inputs")
  if((path "/with/draft") in kind &&
     (kind[path "/with/draft"]!="scalar" || tolower(value[path "/with/draft"])!="false"))
   reject(1,"a release attempt must publish its successful upload")
  clean=prefix "/" (attempt[i]+1)
  if(!valid_cleanup(clean,i==3))reject(1,"retry cleanup must use the shared exact repo/tag operation and the expected retry or final exit")
 }
 printf "{\"cases\":[\n"
 scenario("first-attempt-succeeds","sxxxxx",0)
 scenario("second-attempt-succeeds","fssxxx",0)
 scenario("third-attempt-succeeds","fsfssx",0)
 scenario("first-cleanup-fails","ffxxxf",0)
 scenario("second-cleanup-fails","fsffxf",0)
 scenario("all-attempts-fail","fsfsff",0)
 scenario("preflight-fails","xxxxxx",1)
 printf "\n]}\n"
}
