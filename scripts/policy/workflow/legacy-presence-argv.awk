# platform: host-agnostic
# spec: tests/policy-workflow-presence-test.sh -- interpret actual shell invocations and their literal workflow arguments.
BEGIN {FS="\t"}
function pres_arg_decode(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function pres_arg_encode(text) {
 gsub(/%/,"%25",text);gsub(/\t/,"%09",text);gsub(/\r/,"%0D",text);gsub(/\n/,"%0A",text)
 return text
}
function pres_leaf(text) {sub(/.*\//,"",text);return text}
function pres_fact(role,value) {print "fact\t" role "\t" (value==""?"-":pres_arg_encode(value))}
function pres_notes_path(text) {return text~/(^|\/)RELEASE_NOTES[.]md$/}
# spec: tests/check-family-conventions-tree-order-test.sh -- keep this direct ordering witness separate from role discovery.
function pres_tree_role(frame,head,first, arg,total) {
 if(tree_site=="")return
 tree_commands++
 total=arg_count[frame]-first+1
 if(head=="$SHIPYARD_SCRIPTS/assert-tree-clean.sh" ||
    head=="${SHIPYARD_SCRIPTS}/assert-tree-clean.sh") {
  if(total==0)tree_role="assertion"
  if(total==1 && arguments[frame,first]=="--record")tree_role="record"
 } else if(command_name[frame]=="shipyard-cmake" && total>=2 &&
           arguments[frame,first]=="--build") {
  arg=arguments[frame,first+1]
  if((arg~/^[A-Za-z0-9_.\/][A-Za-z0-9_.\/-]*$/) ||
     (arg=="--preset" && arguments[frame,first+2]~/^[A-Za-z0-9_.-]+$/))tree_role="build"
 }
}
# spec: tests/policy-workflow-presence-test.sh -- known CTest query options cannot run tests.
function pres_ctest_query(frame,first, i,option) {
 for(i=first;i<=arg_count[frame];i++) {
  option=arguments[frame,i]
  if(option~/^(--help|--version|-N|--show-only(=(human|json-v1))?)$/)return 1
  if(option~/^--(test-dir|preset)$/ && i<arg_count[frame]) {i++;continue}
  if(option=="--output-on-failure")continue
  return 0
 }
 return 0
}
# spec: tests/policy-workflow-presence-test.sh -- retain only known compatibility wrapper paths and real variable expansion.
function pres_legacy_notes(head,expanded) {
 if(expanded)return head=="$SHIPYARD_SCRIPTS/release-notes-file.sh" ||
                    head=="${SHIPYARD_SCRIPTS}/release-notes-file.sh"
 if(head=="/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/scripts/release-notes-file.sh")return 1
 return scope=="shell-notes-root" && head~/^([.]\/)?(build|scripts|[.]shipyard\/scripts)\/release-notes-file[.]sh$/
}
# spec: tests/check-family-conventions-2-test.sh -- closed literal signer operands follow the shared signer's option grammar.
function pres_sign_missing(frame,first, i,key,value,product,feed) {
 for(i=first;i<=arg_count[frame];i++) {
  key=arguments[frame,i]
  if(key=="--allow-key-change")continue
  if(key!~/^--(product|feed-dir|signer|verifier|pubkey|key-change-reason|channel-title|version|pkg-url|notes-file|pkg|min-os)$/)return 0
  value=arguments[frame,++i]
  if(value~/[$`*?{}~]/ || index(value,"[") || index(value,"]"))return 0
  if(key=="--product")product=value
  if(key=="--feed-dir")feed=value
 }
 return product=="" || feed==""
}
function pres_call(frame, head,base,i,arg,first,gh_operation,operand,last,notes_flag,head_expanded,stdin_shell,after_dash,syntax_only) {
 head=command_name[frame];base=pres_leaf(head);first=1;head_expanded=command_expanded[frame]
 if(base~/^(sh|bash|dash|ksh|zsh)$/) {
  for(i=1;i<=arg_count[frame];i++) {
   arg=arguments[frame,i]
   if(arg=="-c" || arg~/^-[A-Za-z]*c[A-Za-z]*$/)return
   if(arg=="--" || arg~/^-[A-Za-z]+$/) {
    if(after_dash || arg~/^-[A-Za-z]*s[A-Za-z]*$/)stdin_shell=1
    if(!after_dash && arg~/^-[A-Za-z]*n[A-Za-z]*$/)syntax_only=1
    if(arg=="--")after_dash=1
    continue
   }
   head=arg;base=pres_leaf(head);first=i+1;head_expanded=argument_expanded[frame,i]
   break
  }
 }
 if(stage_product_only) {
  if(!syntax_only && !stdin_shell && head!~/[[:space:]=]/ &&
     ((first==1 && head~/\/stage_product[.]sh$/) ||
      (first>1 && command_name[frame]~/^(sh|\/bin\/sh)$/ && base=="stage_product.sh")))
   pres_fact("stage-product")
  return
 }
 if(!syntax_only && !stdin_shell)pres_tree_role(frame,head,first)
 if(details && !stdin_shell && pres_legacy_notes(head,head_expanded))pres_fact("notes-wrapper")
 if(head~/(^|\/)build\/version[.]sh$/)pres_fact("version-wrapper")
 if(!syntax_only && !stdin_shell) {
  # spec: tests/policy-workflow-presence-test.sh -- the shared runner's inspection modes only classify existing evidence.
  if(base=="run-repo-tests.sh" && arguments[frame,first]!~/^--(inspect-crash|inspect-bats|classify)$/)
   pres_fact("run-repo-tests")
  if(base~/^(ctest|shipyard-ctest)$/ && !pres_ctest_query(frame,first))pres_fact("ctest")
 }
 if(base=="sign_and_appcast.sh") {
  pres_fact("sign-appcast")
  if(release_scan && details && !syntax_only && !stdin_shell)pres_fact("release-sign-appcast")
  if(!stdin_shell && (head=="$SHIPYARD_SCRIPTS/sign_and_appcast.sh" ||
     head=="${SHIPYARD_SCRIPTS}/sign_and_appcast.sh") && pres_sign_missing(frame,first))
   pres_fact("sign-arguments-missing")
 }
 if(!syntax_only && !stdin_shell && base=="check-artifact-conformance.sh")pres_fact("artifact-conformance")
 if(!syntax_only && !stdin_shell && base=="assert-tree-clean.sh") {
  if(first>arg_count[frame])pres_fact("tree-check")
  if(arguments[frame,first]=="--record")pres_fact("tree-record")
 }
 if(base~/^(echo|printf)$/)return
 if(base=="gh"){
  operand=0
  for(i=first;i<=arg_count[frame];i++) {
   arg=arguments[frame,i]
   if(operand){operand=0;continue}
   if(arg~/^(-R|--repo)$/){operand=1;continue}
   if(arg~/^-/)continue
   if(gh_operation==""){gh_operation=arg;continue}
   if(gh_operation=="release" && arg=="create")gh_operation="release-create"
   break
  }
 }
 for(i=first;i<=arg_count[frame];i++) {
  arg=arguments[frame,i]
  if(arg~/^[^[:cntrl:]]+[.]pkg$/)pres_fact("package-artifact")
  if(gh_operation=="release-create" && arg~/^--generate-notes(=true)?$/)pres_fact("generated-notes")
  if(base~/^(sign_and_appcast[.]sh|gen_appcast[.]sh)$/ || gh_operation=="release-create") {
   if(arg=="--notes-file" || (gh_operation=="release-create" && arg=="-F")) {
    if(i<arg_count[frame])pres_fact("notes-file",arguments[frame,++i])
    notes_flag=1
   } else if(arg~/^--notes-file=./) {pres_fact("notes-file",substr(arg,14));notes_flag=1}
  }
  if(arg!~/^-/)last=arg
 }
 if(base=="gen_appcast.sh" && !notes_flag && arg_count[frame]>=first+4)
  pres_fact("notes-file",arguments[frame,first+4])
 if(base=="cp" && pres_notes_path(last))pres_fact("notes-write")
}
$1=="start" && NF==4+details && $2~/^[0-9]+$/ {
 if($2 in command_name)invalid=1
 command_name[$2]=pres_arg_decode($4);command_expanded[$2]=$5+0;next
}
$1=="arg" && NF==3+details && ($2 in command_name) {
 arguments[$2,++arg_count[$2]]=pres_arg_decode($3)
 argument_expanded[$2,arg_count[$2]]=$4+0;next
}
$1=="write" && NF==3 && ($2 in command_name) {if(pres_notes_path(pres_arg_decode($3)))pres_fact("notes-write");next}
$1=="end" && NF==2 && ($2 in command_name) {
 pres_call($2)
 for(index_arg=1;index_arg<=arg_count[$2];index_arg++) {
  delete arguments[$2,index_arg]
  delete argument_expanded[$2,index_arg]
 }
 delete arg_count[$2];delete command_name[$2];delete command_expanded[$2];next
}
{invalid=1}
END {
 for(frame in command_name)invalid=1
 if(!invalid && tree_commands==1 && tree_role!="" && tree_out!="") {
  split(tree_site,site,":")
  printf "%s\t%s\t%s\n",site[1],site[2],tree_role >> tree_out
 }
 exit invalid?2:0
}
