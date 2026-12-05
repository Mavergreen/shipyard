# platform: host-agnostic
# spec: tests/policy-linux-preflight-test.sh -- the mandatory shared version check consumes the derived tag and publishes the resulting outputs.
function version_command(line, args, i,key,arg,n) {
 for(key in args)delete args[key]
 n=split_arguments(line)
 if(n<2 || words[1]!="sh" || quoted_literal[2])return ""
 if(words[2]~/^[$]SHIPYARD_SCRIPTS\// && version_installed)key=substr(words[2],19)
 else if(words[2]~/^scripts\// && ENVIRON["SHIPYARD_SELF_VERSION"]=="1")key=substr(words[2],9)
 else return ""
 for(i=3;i<=n;i++) {
  arg=words[i]
  if(arg=="--shipping") {
   if(arg in args)return ""
   args[arg]=1
  } else if(arg~/^--(product|mode|version|sha|publishing)$/) {
   if(arg in args || i==n || quoted_literal[i+1])return ""
   args[arg]=words[++i]
  } else return ""
 }
 return key
}
function version_recipe(step, jobpath, parts, n,i,line,separator,destination,command,tool,args,
                        modevar,tagvar,publishvar,product,mode,checked,tagout,pubout,modeout,guard,publish_policy,matched,publish_key,program) {
 if(!required(step) || value[step "/id"]!~/^[A-Za-z_][A-Za-z0-9_-]*$/ ||
    ((step "/working-directory") in kind && value[step "/working-directory"]!=".") ||
    ((step "/shell") in kind && value[step "/shell"]!~/^(sh|bash)$/) ||
    ((step "/env/GITHUB_SHA") in kind) || ((step "/env/GITHUB_OUTPUT") in kind) ||
    ((step "/env/GITHUB_EVENT_NAME") in kind && compact(value[step "/env/GITHUB_EVENT_NAME"])!="${{github.event_name}}") ||
    ((step "/env/GITHUB_REF") in kind))return 0
 program=value[step "/run"]
 gsub(/\\\n[ \t]*/," ",program)
 n=split(program,parts,"\n")
 publish_key="publishing"
 for(i=1;i<=n;i++) {
  line=parts[i];sub(/^[ \t]+/,"",line);sub(/[ \t]+$/,"",line)
  if(line=="" || substr(line,1,1)=="#" || line~/^set -e(u)?$/)continue
  if(line~/^[A-Za-z_][A-Za-z0-9_]*="[$][(].*[)]"$/ && !checked) {
   separator=index(line,"=");destination=substr(line,1,separator-1)
   command=substr(line,separator+4,length(line)-separator-5)
   tool=version_command(command,args)
   if(tool=="release-mode.sh" && !modevar && !tagvar && !args["--product"] &&
      !args["--mode"] && !args["--version"] && !args["--sha"] && !args["--publishing"] && !args["--shipping"]) {modevar=destination;continue}
   if(tool=="release-version.sh" && !tagvar && destination!=modevar && args["--product"]~/^[A-Za-z0-9_-]+$/ &&
      (!args["--mode"] || args["--mode"]~/^(auto|local)$/ ||
       (modevar && args["--mode"]=="$" modevar)) && !args["--shipping"] &&
      !args["--version"] && !args["--sha"] && !args["--publishing"]) {
    tagvar=destination;product=args["--product"];mode=args["--mode"];continue
   }
   if(tool=="check-release-version.sh" && tagvar && !publishvar && destination!=tagvar && destination!=modevar &&
      args["--shipping"] && args["--product"]==product && args["--sha"]=="$GITHUB_SHA" &&
      !args["--mode"] && !args["--version"] && !args["--publishing"]) {
    publishvar=destination;publish_policy="shipping";continue
   }
   return 0
  }
  if(tagvar && modevar && !publishvar && line~/^[A-Za-z_][A-Za-z0-9_]*=no$/) {
   destination=substr(line,1,length(line)-3)
   if(destination==modevar || destination==tagvar || i==n)return 0
   guard=parts[++i];sub(/^[ \t]+/,"",guard);sub(/[ \t]+$/,"",guard)
   if(guard=="if [ \"$GITHUB_EVENT_NAME\" = workflow_dispatch ] && [ \"$GITHUB_REF\" = refs/heads/main ]; then " destination "=yes; fi") {
    publish_policy="main-dispatch"
   } else {
    if(!port_release_condition(step,jobpath,guard,parts[i+1],parts[i+2],modevar,tagvar,destination))return 0
    publish_policy="untagged-port";publish_key="publish";i+=2
   }
   publishvar=destination;continue
  }
  if(!checked && publishvar && version_command(line,args)=="check-release-version.sh" &&
     !args["--shipping"] && args["--product"]==product && args["--mode"]==mode &&
     args["--sha"]=="$GITHUB_SHA" && args["--version"]=="$" tagvar &&
     args["--publishing"]=="$" publishvar) {
   checked=1;continue
  }
  if(!checked)return 0
  if(publish_policy=="untagged-port" && mode=="$" modevar && !tagout && !pubout && !modeout &&
     line=="{ echo \"tag=$" tagvar "\"; echo \"publish=$" publishvar "\"; echo \"mode=$" modevar "\"; } >> \"$GITHUB_OUTPUT\"") {
   tagout=pubout=modeout=1;continue
  }
  if(publish_policy=="untagged-port" && tagout && pubout && modeout &&
     line=="echo \"version=$" tagvar " publish=$" publishvar " mode=$" modevar "\"")continue
  if(line=="echo \"tag=$" tagvar "\" >> \"$GITHUB_OUTPUT\"" && !tagout) {tagout=1;continue}
  if(line=="echo \"" publish_key "=$" publishvar "\" >> \"$GITHUB_OUTPUT\"" && !pubout) {pubout=1;continue}
  if(modevar && mode=="$" modevar && line=="echo \"mode=$" modevar "\" >> \"$GITHUB_OUTPUT\"" && !modeout) {modeout=1;continue}
  return 0
 }
 command="${{steps." value[step "/id"] ".outputs."
 matched=tagout && pubout && compact(value[jobpath "/outputs/tag"])==command "tag}}" &&
        compact(value[jobpath "/outputs/" publish_key])==command publish_key "}}" &&
        ((!modeout && !((jobpath "/outputs/mode") in kind)) ||
         (modeout && compact(value[jobpath "/outputs/mode"])==command "mode}}"))
 if(matched && (publish_policy=="shipping" || modeout)) {
  version_publish_policy=publish_policy
  version_publish_product=product
  version_publish_output=publish_key
 }
 return matched
}
# spec: tests/policy-linux-preflight-test.sh -- the direct port caller selects local releases and unminted upstream tags on main.
function port_release_condition(step,jobpath,guard,inner,end_if,modevar,tagvar,publishvar) {
 sub(/^[ \t]+/,"",inner);sub(/[ \t]+$/,"",inner)
 sub(/^[ \t]+/,"",end_if);sub(/[ \t]+$/,"",end_if)
 return !(step "/env/GITHUB_REF_NAME" in kind) && !(jobpath "/env/GITHUB_REF_NAME" in kind) &&
        !("$/env/GITHUB_REF_NAME" in kind) && guard=="if [ \"$GITHUB_REF_NAME\" = main ] && [ \"$GITHUB_EVENT_NAME\" != pull_request ]; then" &&
        inner=="if [ \"$" modevar "\" = local ] || ! git rev-parse -q --verify \"refs/tags/$" tagvar "\" >/dev/null; then " publishvar "=yes; fi" &&
        end_if=="fi" && compact(value[step "/env/LOCAL_RELEASE"])=="${{inputs.local_release}}"
}
function inspect_version_job(job, path,i,step,command,p,root_ready,verified) {
 if(job!="version-check")return
 path="$/jobs/" job
 if(("$/defaults/run" in kind) || ((path "/defaults/run") in kind))return
 for(p in kind)if(p~/^[$]\/(env|jobs\/version-check\/env)\/(GITHUB_SHA|GITHUB_OUTPUT|GITHUB_EVENT_NAME|GITHUB_REF|SHIPYARD_SCRIPTS|MAVERICKS_ROOT)$/)return
 version_installed=0
 for(i=0;((path "/steps/" i) in kind);i++) {
  step=path "/steps/" i;command=value[step "/uses"]
  if(command~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ && (value[step "/with/path"]=="" || value[step "/with/path"]==".")) {
   root_ready=current_checkout(step) && value[step "/with/fetch-depth"]=="0";version_installed=0
   continue
  }
  if(!root_ready)continue
  if(tolower(command)~/^mavergreen\/shipyard\/[.]github\/actions\/install@v1([.][0-9]+[.][0-9]+)?$/ && required(step)) {
   version_installed=1;continue
  }
  if(command~/^actions\/cache@v[0-9]+([.][0-9]+)*$/)continue
  if(verified)continue
  if(((step "/env/SHIPYARD_SCRIPTS") in kind) || ((step "/env/MAVERICKS_ROOT") in kind) ||
     !version_recipe(step,path))return
  verified=1
 }
 if(verified==1)print "early\t" job "\t" version_publish_policy "\t" version_publish_product "\t" (version_publish_output==""?"publishing":version_publish_output)
}
