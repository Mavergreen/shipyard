# platform: host-agnostic
# spec: tests/policy-tree-clean-paired-test.sh -- compare eligible operations in the same job instance and source checkout.
function tree_clean_path(text, previous) {
 sub(/^\$[{][{][ \t]*github[.]workspace[ \t]*[}][}](\/|$)/,"./",text)
 if(text~/^\//)fail("tree-clean pairing requires a workspace-relative path")
 do {
  previous=text
  sub(/^\.\//,"",text);sub(/\/$/,"",text)
 } while(text!=previous)
 if(text=="" || text==".")return "."
 if(text!~/^[A-Za-z0-9_.-]+(\/[A-Za-z0-9_.-]+)*$/ || text~/(^|\/)\.\.?($|\/)/)
  fail("tree-clean pairing requires a literal workspace-relative path")
 return text
}
function tree_clean_default(wf,job,step,field, fallback,path) {
 path="$/jobs/" job "/steps/" step "/" field
 if((wf SUBSEP path) in kind)return value[wf,path]
 path="$/jobs/" job "/defaults/run/" field
 if((wf SUBSEP path) in kind)return value[wf,path]
 path="$/defaults/run/" field
 return (wf SUBSEP path) in kind?value[wf,path]:fallback
}
function tree_clean_eligible(job,step) {
 return step_selected[case_index,job,step] && step_actual_outcomes[case_index,job,step]!="skipped"
}
function tree_clean_checkout(wf,job,instance,step,dir, i,selected,best,path,checkout,repository) {
 selected=-1
 for(i=0;i<step;i++) {
  path="$/jobs/" job "/steps/" i
  if(tolower(value[wf,path "/uses"])!~/^actions\/checkout@[^ \t]+$/ || !tree_clean_eligible(instance,i))continue
  checkout=tree_clean_path(value[wf,path "/with/path"])
  if(checkout!="." && dir!=checkout && index(dir,checkout "/")!=1)continue
  if(selected>=0 && best!="." && (checkout=="." || length(checkout)<length(best)))continue
  selected=i;best=checkout
 }
 tree_checkout_root=best
 if(selected<0)return selected
 path="$/jobs/" job "/steps/" selected
 repository=value[wf,path "/with/repository"]
 gsub(/[ \t]/,"",repository)
 if(step_actual_outcomes[case_index,instance,selected]!="success" || (repository!="" && repository!="${{github.repository}}"))
  fail("tree-clean pairing requires a successful checkout of the caller repository")
 return selected
}
function tree_clean_gate(text, lines,n,i,line,command,role) {
 n=split(text,lines,"\n")
 for(i=1;i<=n;i++) {
  line=lines[i];sub(/^[ \t]*/,"",line);sub(/[ \t]*$/,"",line)
  if(line=="" || line~/^#/ || (line=="set -eu" && command==""))continue
  if(command!="")return ""
  command=line
 }
 if(command~/ --record$/) {sub(/ --record$/,"",command);role="record"}
 else role="after"
 if(command~/^sh[ \t]+(\.\/)?scripts\/assert-tree-clean[.]sh$/)return role ":local"
 if(command~/^sh[ \t]+"\$SHIPYARD_SCRIPTS\/assert-tree-clean[.]sh"$/)return role ":installed"
 return ""
}
function tree_clean_shell(wf,job,step, shell) {
 shell=tree_clean_default(wf,job,step,"shell","sh")
 if(shell!~/^(bash|sh)$/)fail("tree-clean pairing needs a host shell with a known checkout")
}
function tree_clean_env(wf,job,step,gate, name,i,path,names) {
 path="$/jobs/" job
 split("GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR ENV BASH_ENV",names," ")
 if(gate~/:installed$/)names[6]="SHIPYARD_SCRIPTS"
 for(i in names) {
  name=names[i]
  if((wf SUBSEP "$/env/" name) in kind || (wf SUBSEP path "/env/" name) in kind ||
     (wf SUBSEP path "/steps/" step "/env/" name) in kind)
   fail("tree-clean pairing cannot prove the checkout with a workflow override of " name)
 }
 path=path "/steps/" step "/env"
 if((wf SUBSEP path "/RUNNER_TEMP") in kind || (wf SUBSEP path "/TMPDIR") in kind)
  fail("tree-clean pairing cannot prove a common manifest path with a step-local temp directory")
}
function tree_clean_step(wf,job,instance,step,checkout, path,cwd,gate,anchor) {
 if(!tree_clean_eligible(instance,step))return ""
 path="$/jobs/" job "/steps/" step
 gate=tree_clean_gate(value[wf,path "/run"])
 if(gate=="")return ""
 cwd=tree_clean_path(tree_clean_default(wf,job,step,"working-directory","."))
 anchor=tree_clean_checkout(wf,job,instance,step,cwd)
 if(anchor!=checkout)return ""
 tree_clean_shell(wf,job,step)
 tree_clean_env(wf,job,step,gate)
 if(gate~/:local$/ && (!ENVIRON["SHIPYARD_TREE_CLEAN_HELPER"] || cwd!=tree_checkout_root))
  fail("tree-clean gate does not invoke the exact tracked Shipyard script from the checkout root")
 if(gate~/:installed$/ && !tree_clean_install(wf,job,instance,step))
  fail("tree-clean gate requires its shared install producer before use")
 if((wf SUBSEP path "/continue-on-error") in kind &&
    (type[wf,path "/continue-on-error"]!="boolean" || value[wf,path "/continue-on-error"]!="false"))
  return "tolerated"
 return gate
}
function tree_clean_install(wf,job,instance,step, i,path) {
 for(i=0;i<step;i++) {
  path="$/jobs/" job "/steps/" i
  if(step_actual_outcomes[case_index,instance,i]=="success" &&
     tolower(value[wf,path "/uses"])~/^mavergreen\/shipyard\/[.]github\/actions\/install@[^ \t]+$/)return 1
 }
 return 0
}
function tree_clean_pair(instance,step,wf,job, subject,dir,checkout,record,i,gate,after) {
 subject=instance "/" step
 if(!tree_clean_eligible(instance,step))return
 if(step_actual_outcomes[case_index,instance,step]=="success" && proof_job_state[instance]=="success")tree_covered[instance,step]=1
 if(!((wf SUBSEP "$/jobs/" job "/steps/" step "/run") in kind))
  fail("an opaque build action needs a source-root producer binding")
 tree_clean_shell(wf,job,step)
 dir=tree_clean_path(tree_clean_default(wf,job,step,"working-directory","."))
 checkout=tree_clean_checkout(wf,job,instance,step,dir)
 if(checkout<0) {
  emit_verdict("tree-clean-paired",subject,"fail","no selected caller checkout precedes the reviewed build")
  return
 }
 for(i=checkout+1;i<step;i++) {
  gate=tree_clean_step(wf,job,instance,i,checkout)
  if(gate~/^record:/ && step_actual_outcomes[case_index,instance,i]=="success")record=gate
  else if(gate!="")record=""
 }
 if(record=="") {
  emit_verdict("tree-clean-paired",subject,"fail","no successful tree record precedes the reviewed build in its checkout")
  return
 }
 if(proof_job_state[instance]!="success")return
 for(i=step+1;(wf SUBSEP "$/jobs/" job "/steps/" i) in kind;i++) {
  gate=tree_clean_step(wf,job,instance,i,checkout)
  if(gate=="")continue
  if(gate=="after" substr(record,7) && step_actual_outcomes[case_index,instance,i]=="success")after=1
  break
 }
 if(after)emit_verdict("tree-clean-paired",subject,"pass","the required tree record and assertion surround the reviewed build in its checkout")
 else emit_verdict("tree-clean-paired",subject,"fail","no required tree assertion follows the reviewed build before any new baseline")
}
function tree_clean_paired( i,key,parts,leaf) {
 if(!role_count["build"])emit_verdict("tree-clean-paired","-","not-applicable","no reviewed build operation in this workflow closure")
 for(i=0;i<operation_count;i++) {
  key=operation_order[i]
  if(operation_role[key]!="build")continue
  split(key,parts,SUBSEP)
  leaf=fold(parts[1]);tree_clean_pair(parts[1],parts[2],leaf_workflow[leaf],leaf_job[leaf])
 }
}
function tree_clean_coverage( i,key) {
 for(i=0;i<operation_count;i++) {
  key=operation_order[i]
  if(operation_role[key]=="build" && !tree_covered[key])
   fail("tree-clean pairing requires a successful selected build and job scenario for every reviewed build operation")
 }
}
