# platform: host-agnostic
# spec: tests/policy-upstream-dispatch-test.sh -- bind the upstream dispatch command and target input without evaluating shell source.
BEGIN {FS="\t"}
$1~/^(map|list|scalar)$/ {
 kind[FILENAME,$2]=$1;type[FILENAME,$2]=$3;value[FILENAME,$2]=$4
}
function member(source,path) {return decode(value[source,path])}
function required(source,path, condition) {
 condition=member(source,path "/if")
 gsub(/[ \t]/,"",condition)
 return (condition=="" || condition=="success()" || condition=="${{success()}}") &&
        (!( (source SUBSEP path "/continue-on-error") in kind) ||
         type[source,path "/continue-on-error"]=="boolean" && member(source,path "/continue-on-error")=="false")
}
function reject(reason) {print reason;exit 1}
END {
 caller=ARGV[1];target=ARGV[2]
 job="$/jobs/ask";step=job "/steps/0"
 if(!required(caller,job) || !required(caller,step) || kind[caller,job "/steps/1"]!="" ||
    kind[caller,job "/needs"]!="" || kind[caller,job "/strategy"]!="" ||
    kind[caller,job "/container"]!="" || kind[caller,job "/services"]!="" ||
    kind[caller,"$/defaults/run"]!="" || kind[caller,job "/defaults/run"]!="" ||
    kind[caller,step "/shell"]!="" || kind[caller,step "/uses"]!="" ||
    member(caller,step "/working-directory")!~/^\.?$/ ||
    member(caller,job "/runs-on")!~/^ubuntu-[A-Za-z0-9.-]+$/)
  reject("the dispatch must run in its supported required Linux job")
 if(kind[caller,"$/env"]!="" || kind[caller,job "/env"]!="")
  reject("the dispatch workflow or job overrides runner context")
 env_root=step "/env/"
 for(node in kind) {
  split(node,parts,SUBSEP)
  if(parts[1]==caller && index(parts[2],env_root)==1 && parts[2]!=env_root "GH_TOKEN")
   reject("the dispatch step overrides runner context")
 }
 caller_token=member(caller,env_root "GH_TOKEN");gsub(/[ \t]/,"",caller_token)
 if(caller_token!="${{github.token}}" || member(caller,"$/permissions/actions")!="write" || kind[caller,job "/permissions"]!="")
  reject("the dispatch must use the caller GitHub token with actions write permission")
 count=split(member(caller,step "/run"),lines,"\n")
 for(i=1;i<=count;i++) {
  line=lines[i];sub(/^[ \t]+/,"",line);sub(/[ \t]+$/,"",line)
  if(line=="" || substr(line,1,1)=="#")continue
  commands[++n]=line
 }
 expected="gh workflow run release.yml --repo \"$GITHUB_REPOSITORY\" --ref main -f upstream_release=true"
 if(n<2 || n>3 || commands[1]!="set -eu" || commands[2]!=expected ||
    (n==3 && commands[3]!~/^echo "[^"`$\\]*"$/))
  reject("the source must dispatch release.yml on main in the caller repository with upstream_release=true")
 input="$/on/workflow_dispatch/inputs/upstream_release/type"
 if(type[target,input]!="string" || member(target,input)!="boolean")
  reject("the target workflow does not declare the upstream_release dispatch boolean")
}
