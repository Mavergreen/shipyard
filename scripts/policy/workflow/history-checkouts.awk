# platform: host-agnostic
# spec: tests/policy-history-complete-test.sh -- bind version history to an earlier complete checkout of the path the command reads.
BEGIN{FS="\t"}
function workspace(path) {
 return path~/^[$](GITHUB_WORKSPACE|[{]GITHUB_WORKSPACE[}])($|\/)/ ||
        path~/^[$][{][{][[:space:]]*github[.]workspace[[:space:]]*[}][}]($|\/)/
}
function relative(path) {
 sub(/^[$](GITHUB_WORKSPACE|[{]GITHUB_WORKSPACE[}])($|\/)/,"",path)
 sub(/^[$][{][{][[:space:]]*github[.]workspace[[:space:]]*[}][}]($|\/)/,"",path)
 while(sub(/^[.]\//,"",path)) {}
 sub(/\/$/,"",path)
 if(path=="" || path==".")return "."
 if(path!~/^[ A-Za-z0-9_.+-]+(\/[ A-Za-z0-9_.+-]+)*$/ ||
    path~/(^|\/)[.][.]?(\/|$)/)return "@unknown"
 return path
}
function target(cwd,root, a,b) {
 a=relative(cwd);b=relative(root)
 if(a=="@unknown" || b=="@unknown")return "@unknown"
 if(workspace(root) || a==".")return b
 return b=="."?a:a "/" b
}
function report(status,line,reason) {if(!ordinary || status!="blocked")print status "\t" line "\t" reason}
function disjoint(path,other) {
 return path!="." && other!="." && index(path "/",other "/")!=1 && index(other "/",path "/")!=1
}
function gated(step, condition,ignore,verdict) {
 condition=step "/if";ignore=step "/continue-on-error";verdict=value[condition]
 gsub(/[[:space:]]+/,"",verdict)
 sub(/^[$][{][{]/,"",verdict);sub(/[}][}]$/,"",verdict)
 return ((condition in kind) && !(type[condition]~/^(string|boolean)$/ && verdict~/^(success\(\)|true)$/)) ||
        ((ignore in kind) && !(type[ignore]=="boolean" && value[ignore]=="false"))
}
function check(path,cwd,root,offset, job,step_num,source,i,prior,uses,checkout,depth,line,reason,release_checkout) {
 job=path;sub(/\/steps\/[0-9]+$/,"",job)
 step_num=path;sub(/^.*\//,"",step_num)
 line=lines[path "/run"]+offset-1
 if(ordinary && (gated(path) || gated(job) || (job "/container") in kind ||
    value[job "/runs-on"]!~/^(ubuntu|macos)-(latest|[0-9]+([.][0-9]+)?)$/ ||
    ("$/env" in kind) || ((job "/env") in kind) || ((path "/env") in kind)))return
 source=target(cwd,root)
 if(source=="@unknown" || ("$/env/MAVERICKS_ROOT" in kind) || ("$/env/SHIPYARD_VERSION_SOURCE_ROOT" in kind) ||
    ((job "/env/MAVERICKS_ROOT") in kind) || ((job "/env/SHIPYARD_VERSION_SOURCE_ROOT") in kind) ||
    ((path "/env/MAVERICKS_ROOT") in kind) || ((path "/env/SHIPYARD_VERSION_SOURCE_ROOT") in kind)) {
  report("blocked",line,"the version command does not establish a checkout-relative source root");return
 }
 for(i=step_num-1;i>=0;i--) {
  prior=job "/steps/" i;uses=tolower(value[prior "/uses"])
  if(uses!~/^actions\/checkout(@|$)/) {
   if(ordinary)return
   continue
  }
  release_checkout=uses~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/
  checkout=relative(value[prior "/with/path"])
  if(checkout=="@unknown" || ((prior "/with/path") in kind && type[prior "/with/path"]!="string")) {
   report("blocked",line,"an earlier checkout has an unresolved source path");return
  }
  if(checkout!=source) {
   # spec: tests/policy-history-complete-test.sh -- an independent helper checkout cannot change the source history.
   if(ordinary && (!release_checkout || gated(prior) || !disjoint(checkout,source)))return
   continue
  }
  if(ordinary && (!release_checkout || ((prior "/with/repository") in kind) || ((prior "/with/ref") in kind)))return
  if(uses!~/^actions\/checkout@[A-Za-z0-9_.\/-]+$/ || gated(prior)) {
   report("blocked",line,"the producing checkout is conditional or has an unresolved action reference");return
  }
  depth=prior "/with/fetch-depth"
  if(!(depth in kind) || (type[depth]~/^(string|number)$/ && value[depth]~/^[1-9][0-9]*$/)) {
   reason=ordinary?"version command reads an earlier shallow checkout":"the version command observes a checkout with a shallow history"
   report("fail",line,reason);return
  }
  if(type[depth]!~/^(string|number)$/ || value[depth]!="0") {
   report("blocked",line,"the producing checkout has no supported literal history depth");return
  }
  report("pass",line,"the version command reads the earlier checkout with full history and tags")
  return
 }
 if(!ordinary)report("fail",line,"the version command has no earlier checkout of the source it reads")
}
FILENAME==ARGV[1] {
 if($1~/^(map|list|scalar)$/) {
  kind[$2]=$1;type[$2]=$3;value[$2]=$4
  if($1=="scalar")lines[$2]=$NF
 }
 next
}
NF!=4 || $3!~/^[1-9][0-9]*$/ || !lines[$1 "/run"] {bad=1;next}
{check($1,$2,$4,$3)}
END{if(bad)exit 2}
