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
# spec: tests/policy-packaged-release-model-test.sh -- the package route binds one exact call and all three outputs.
function packaged_call_present(path, p) {
 for(p in kind)
  if(index(p,path "/steps/")==1 && p~/\/run$/ && index(value[p],"packaged-release-preflight.sh"))return 1
 return 0
}
function packaged_default_false(definition) {
 return kind[definition]=="map" && type[definition "/type"]=="string" && value[definition "/type"]=="boolean" &&
        type[definition "/default"]=="boolean" && value[definition "/default"]=="false"
}
function packaged_flag(inputs,step,name,variable, definition,expression,quote) {
 definition=inputs "/" name
 quote=sprintf("%c",39)
 expression="^[ \t]*[$][{][{][ \t]*inputs[.]" name "[ \t]*&&[ \t]*" quote "true" quote \
            "[ \t]*[|][|][ \t]*" quote "false" quote "[ \t]*[}][}][ \t]*$"
 return packaged_default_false(definition) && type[step "/env/" variable]=="string" &&
        value[step "/env/" variable]~expression
}
function packaged_read_permission(path, permissions,p) {
 permissions=(path "/permissions" in kind) ? path "/permissions" : "$/permissions"
 if(kind[permissions]!="map" || type[permissions "/contents"]!="string" || value[permissions "/contents"]!="read")return 0
 for(p in kind)if(index(p,permissions "/")==1 && p!=permissions "/contents")return 0
 return 1
}
function packaged_call(path, checkout,install,step,inputs,p,program,id,output_prefix,n,reconcile,replay_input) {
 checkout=path "/steps/0";install=path "/steps/1";step=path "/steps/2"
 inputs="$/on/workflow_dispatch/inputs"
 if((path "/steps/3") in kind || ("$/env") in kind || (path "/env") in kind ||
    !required(checkout) || !required(install) || !required(step) ||
    value[checkout "/uses"]!~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ ||
    !current_checkout(checkout) || value[checkout "/with/fetch-depth"]!="0" ||
    type[checkout "/with/persist-credentials"]!="boolean" || value[checkout "/with/persist-credentials"]!="false" ||
    tolower(value[install "/uses"])!~/^mavergreen\/shipyard\/[.]github\/actions\/install@v1([.][0-9]+[.][0-9]+)?$/ ||
    ((install "/with") in kind) || ((checkout "/env") in kind) || ((install "/env") in kind) ||
    ((checkout "/run") in kind) || ((install "/run") in kind) || ((step "/uses") in kind) ||
    ((step "/working-directory") in kind && value[step "/working-directory"]!=".") ||
    ((step "/shell") in kind && value[step "/shell"]!~/^(sh|bash)$/))return ""
 if(kind[inputs]!="map" || !packaged_flag(inputs,step,"local_release","LOCAL_RELEASE"))return ""
 replay_input=inputs "/final_byte_replay"
 if((replay_input in kind) && !packaged_default_false(replay_input))return ""
 reconcile=((inputs "/reconcile") in kind)
 if(reconcile && (!packaged_flag(inputs,step,"reconcile","RECONCILE") || !packaged_read_permission(path) ||
    type[step "/env/GH_TOKEN"]!="string" ||
    value[step "/env/GH_TOKEN"]!~/^[ \t]*[$][{][{][ \t]*github[.]token[ \t]*[}][}][ \t]*$/))return ""
 for(p in kind) {
  if(index(p,checkout "/with/")==1 && p!~/\/(repository|ref|path|fetch-depth|persist-credentials)$/)return ""
  if(index(p,step "/env/")==1 && p!=step "/env/LOCAL_RELEASE" &&
     !(reconcile && (p==step "/env/RECONCILE" || p==step "/env/GH_TOKEN")))return ""
  if(index(p,inputs "/")==1 && substr(p,length(inputs)+2)!~/^(local_release|reconcile|final_byte_replay)(\/(type|default|description|required))?$/)return ""
  if(index(p,path "/outputs/")==1 && p!~/\/(version|publish|mode)$/)return ""
 }
 id=value[step "/id"]
 if(id!~/^[A-Za-z_][A-Za-z0-9_-]*$/ || id==value[checkout "/id"] || id==value[install "/id"])return ""
 output_prefix="^[ \t]*[$][{][{][ \t]*steps[.]" id "[.]outputs[.]"
 if(value[path "/outputs/version"]!~(output_prefix "version[ \t]*[}][}][ \t]*$") ||
    value[path "/outputs/publish"]!~(output_prefix "publish[ \t]*[}][}][ \t]*$") ||
    value[path "/outputs/mode"]!~(output_prefix "mode[ \t]*[}][}][ \t]*$"))return ""
 program=value[step "/run"]
 gsub(/\\\n[ \t]*/," ",program);sub(/\n$/,"",program)
 if(program~/[\r\n#]/ || !sub(/[ \t]+>>[ \t]+"\$GITHUB_OUTPUT"[ \t]*$/,"",program))return ""
 if(program!~ /[ \t]+"\$SHIPYARD_SCRIPTS\/packaged-release-preflight[.]sh"[ \t]+/ ||
    program!~ /[ \t]+"\$GITHUB_EVENT_NAME"[ \t]+/ || program!~ /[ \t]+"\$GITHUB_REF"[ \t]+/ ||
    program!~ /[ \t]+"\$GITHUB_SHA"[ \t]+/ || program!~ /[ \t]+"\$LOCAL_RELEASE"[ \t]+/)return ""
 n=split_arguments(program)
 if(words[1]!="sh" || words[2]!="$SHIPYARD_SCRIPTS/packaged-release-preflight.sh" ||
    words[3]!="--root" || words[4]!="." || words[5]!="--product" || words[6]!~/^[a-z0-9][a-z0-9-]*$/ ||
    words[7]!="--event" || words[8]!="$GITHUB_EVENT_NAME" || words[9]!="--ref" || words[10]!="$GITHUB_REF" ||
    words[11]!="--sha" || words[12]!="$GITHUB_SHA" || words[13]!="--local-release" || words[14]!="$LOCAL_RELEASE" ||
    words[15]!="--reconcile" || quoted_literal[2] || quoted_literal[8] ||
    quoted_literal[10] || quoted_literal[12] || quoted_literal[14])return ""
 if(reconcile) {
  if(n!=18 || words[16]!="$RECONCILE" || words[17]!="--github-repository" || words[18]!="$GITHUB_REPOSITORY" ||
     quoted_literal[16] || quoted_literal[18] || program!~/[ \t]+"\$RECONCILE"[ \t]+--github-repository[ \t]+"\$GITHUB_REPOSITORY"[ \t]*$/)return ""
  version_publish_policy="packaged-reconcile"
 } else {
  if(n!=16 || words[16]!="false")return ""
  version_publish_policy="packaged-manual"
 }
 return words[6]
}
function inspect_version_job(job, path,i,step,command,p,root_ready,verified,product) {
 if(job!="version-check")return
 path="$/jobs/" job
 if(("$/defaults/run" in kind) || ((path "/defaults/run") in kind))return
 for(p in kind)if(p~/^[$]\/(env|jobs\/version-check\/env)\/(GITHUB_SHA|GITHUB_OUTPUT|GITHUB_EVENT_NAME|GITHUB_REF|SHIPYARD_SCRIPTS|MAVERICKS_ROOT)$/)return
 if(packaged_call_present(path)) {
  product=packaged_call(path)
  if(product!="")print "early\t" job "\t" version_publish_policy "\t" product "\tpublish"
  return
 }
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
