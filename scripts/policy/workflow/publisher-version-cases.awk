# platform: host-agnostic
# spec: tests/policy-publisher-version-test.sh -- the published tuple must be the tuple checked from the full target checkout.

function must_succeed(path, gate) {
 gate=path "/continue-on-error"
 return !(gate in kind) || (type[gate]=="boolean" && value[gate]=="false")
}
function same_caller_target(path,target, text) {
 if(kind[path]!="scalar" || type[path]!="string")return 0
 text=value[path]
 gsub(/\$[{][{][ \t]*/,"${{",text)
 gsub(/[ \t]*[}][}]/,"}}",text)
 gsub(/[ \t]*[|][|][ \t]*/,"||",text)
 return text==target
}
function version_command(text, lines, count, i, command, piece) {
 gsub(/%09/,"\t",text)
 count=split(text,lines,"%0A")
 for(i=1;i<=count;i++) {
  piece=lines[i]
  sub(/^[ \t]*/,"",piece)
  if(piece=="")continue
  if(substr(piece,length(piece))=="\\") {
   command=command substr(piece,1,length(piece)-1)
   if(i==count)return ""
  } else {
   command=command piece
   while(++i<=count)if(lines[i]~/[^ \t]/)return ""
   break
  }
 }
 return command
}
function verify_caller_checkout(path,target, field) {
 if(tolower(value[path "/uses"])!~/^actions\/checkout@[^ \t]+$/ ||
    !same_caller_target(path "/with/repository","${{github.repository}}") ||
    !same_caller_target(path "/with/ref",target) ||
    kind[path "/with/fetch-depth"]!="scalar" || value[path "/with/fetch-depth"]!="0" ||
    !must_succeed(path))
  reject(1,"the caller must be checked out at the release target with full history")
 for(field in kind)if(index(field,path "/with/")==1) {
  if(field!~ /\/(repository|ref|path|fetch-depth|fetch-tags|persist-credentials|token|submodules|lfs)$/)
   reject(1,"caller checkout inputs can restrict or redirect the required target checkout")
 }
}
function verify_version_step(path,target, wanted,shell,dir) {
 wanted="sh .shipyard/scripts/check-release-version.sh --root .caller --product \"$PRODUCT\" --version \"$VERSION\" --sha \"$TARGET\" --mode \"$MODE\" --publishing yes --notes-file \"dist/$NOTES\""
 shell=path "/shell";dir=path "/working-directory"
 if(version_command(value[path "/run"])!=wanted || !must_succeed(path) ||
    (shell in kind && value[shell]!~/^(bash|sh)$/) || (dir in kind && value[dir]!=".") ||
    !same_caller_target(path "/env/TARGET",target) ||
    !same_caller_target(path "/env/PRODUCT","${{inputs.product}}") ||
    !same_caller_target(path "/env/VERSION","${{inputs.version}}") ||
    !same_caller_target(path "/env/MODE","${{inputs.release-mode}}") ||
    !same_caller_target(path "/env/NOTES","${{inputs.notes-file}}"))
  reject(1,"the required gate must rederive the target version with its publishing mode and notes")
}
function required_publisher_case(name,failed,asset_mode,replay_name, i,outcome,expected,context) {
 if(required_publisher_cases++)printf ",\n"
 context="{\"inputs\":{\"final-byte-replay-artifact\":\"" replay_name "\""
 if(asset_mode!="")context=context ",\"assets\":\"" asset_mode "\""
 context=context "}}"
 printf "{\"name\":\"%s\",\"context\":%s,\"outcomes\":{\"%s\":\"%s\"},",name,context,job,(failed>=0?"failure":"success")
 printf "\"outputs\":{},\"cancelled\":false,\"step_outputs\":{},\"step_outcomes\":{\"%s\":[",job
 for(i=0;i<steps;i++) {
  if(i)printf ","
  outcome=i==failed?"failure":"success"
  expected="any"
  if(required_publisher_gate[i])expected=failed>=0 && i>failed?"skipped":outcome
  if(publisher_replay_step==i+1 || publisher_replay_readers_step==i+1)
   expected=(replay_name=="" || (failed>=0 && i>failed))?"skipped":outcome
  if(failed>=0 && (is_release[i] || suppress_after_gate_failure[i]))expected="skipped"
  if(i==attempt[1] && failed<0)expected="success"
  printf "\"%s\"",outcome
  print name "\t" job "\t" i "\t" expected >> expectations
 }
 printf "]}}"
}
function publisher_checkouts(target,before, i,path,callers,helpers) {
 for(i=0;i<steps;i++) {
  path=prefix "/" i
  if(value[path "/with/path"]==".shipyard") {
   if(tolower(value[path "/uses"])!~/^actions\/checkout@[^ \t]+$/ ||
      value[path "/with/repository"]!="Mavergreen/shipyard" ||
      !same_caller_target(path "/with/ref","${{inputs.shipyard-ref}}") || !must_succeed(path))
    reject(1,"the gate must use the declared shared Shipyard checkout")
   helpers++;helper_checkout=i
  }
  if(value[path "/with/path"]==".caller") {
   verify_caller_checkout(path,target)
   caller_checkout=i;callers++
  }
 }
 if(helpers!=1 || callers!=1 || helper_checkout>=before || caller_checkout>=before)
  reject(1,"the gate must follow both the target and shared Shipyard checkouts")
 required_publisher_gate[caller_checkout]=required_publisher_gate[helper_checkout]=1
}
function publisher_version( target,path,i,gates) {
 target="${{inputs.target-commitish||github.sha}}"
 for(i=0;i<steps;i++) {
  path=prefix "/" i
  if(value[path "/run"]~/check-release-version[.]sh/) {
   verify_version_step(path,target)
   verification=i;gates++
  }
 }
 if(!attempts || gates!=1 || verification>=attempt[1])
  reject(1,"one version gate must run before the first publication")
 publisher_checkouts(target,verification)
 for(i=1;i<=attempts;i++) {
  path=prefix "/" attempt[i]
  if(!same_caller_target(path "/with/target_commitish",target) ||
     !same_caller_target(path "/with/tag_name","${{inputs.version}}") ||
     !same_caller_target(path "/with/body_path","dist/${{inputs.notes-file}}"))
   reject(1,"each publication must use the version, target and notes the gate checked")
  is_release[attempt[i]]=1
 }
 required_publisher_gate[verification]=1
 printf "{\"cases\":[\n"
 required_publisher_case("verified-version",-1)
 required_publisher_case("version-check-fails",verification)
 required_publisher_case("target-checkout-fails",caller_checkout)
 required_publisher_case("helper-checkout-fails",helper_checkout)
 printf "\n]}\n"
}

function publisher_tag( group,path,i,gates,tag_gate,node) {
 group=job_path "/concurrency"
 if(kind[group]!="map" ||
    !same_caller_target(group "/group","shipyard-publish-${{inputs.version}}") ||
    !same_caller_target(group "/queue","max") ||
    type[group "/cancel-in-progress"]!="boolean" || value[group "/cancel-in-progress"]!="false")
  reject(1,"same-tag publication jobs must queue without canceling the current job")
 if(attempts!=3)reject(1,"three release attempts must follow the tag gate")
 for(i=0;i<steps;i++) {
  path=prefix "/" i
  if(value[path "/run"]~/assert_tag_publishable[.]sh/) {
   if(version_command(value[path "/run"])!="sh .shipyard/scripts/assert_tag_publishable.sh \"$VER\" \"https://github.com/$REPO\"" ||
      !must_succeed(path) ||
      ((path "/shell") in kind && value[path "/shell"]!~/^(bash|sh)$/) ||
      ((path "/working-directory") in kind && value[path "/working-directory"]!=".") ||
      !same_caller_target(path "/env/VER","${{inputs.version}}") ||
      !same_caller_target(path "/env/REPO","${{github.repository}}"))
    reject(1,"require the exact shared guard for the caller repository and published tag")
   for(node in kind)
    if(index(node,path "/env/")==1 && node!=path "/env/VER" && node!=path "/env/REPO")
     reject(1,"the tag guard may only bind the caller repository and version")
   tag_gate=i;gates++
  }
  if(value[path "/run"]~/delete-draft-release[.]sh/)suppress_after_gate_failure[i]=1
 }
 if(gates!=1 || tag_gate>=attempt[1])
  reject(1,"one required tag gate must precede every release attempt")
 publisher_checkouts("${{inputs.target-commitish||github.sha}}",tag_gate)
 for(i=1;i<=attempts;i++) {
  path=prefix "/" attempt[i]
  if(!same_caller_target(path "/with/tag_name","${{inputs.version}}") ||
     ((path "/with/repository") in kind &&
      !same_caller_target(path "/with/repository","${{github.repository}}")))
   reject(1,"each release attempt must use the repository and tag the gate checked")
  is_release[attempt[i]]=1
 }
 required_publisher_gate[tag_gate]=1
 printf "{\"cases\":[\n"
 required_publisher_case("free-tag",-1)
 required_publisher_case("tag-refused",tag_gate)
 required_publisher_case("helper-checkout-fails",helper_checkout)
 printf "\n]}\n"
}
