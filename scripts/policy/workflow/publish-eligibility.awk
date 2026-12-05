# platform: host-agnostic
# spec: tests/policy-publish-eligible-test.sh -- evaluate the reviewed release decision under actual source trigger selection.
function release_decision( i,key,parts,job,step,wf,j,path,id,steps,outputs,f,n,raw) {
 for(i=0;i<operation_count;i++) {
  key=operation_order[i];if(operation_role[key]!="version")continue
  split(key,parts,SUBSEP);job=parts[1];step=parts[2];wf=leaf_workflow[fold(job)];j=leaf_job[fold(job)]
  path="$/jobs/" j "/steps/" step;id=value[wf,path "/id"]
  if(id=="" || !((step_outputs SUBSEP fold(job)) in members))continue
  steps=required_member(step_outputs,job,"map")
  if(!((steps SUBSEP fold(id)) in members))continue
  outputs=required_member(steps,id,"map")
  for(f=0;f<sizes[outputs];f++)if(order[outputs,f]~/^(publish|publishing|release)$/) {
   if(n++)fail("multiple reviewed version decision outputs")
   raw=values[required_member(outputs,order[outputs,f],"string")]
   publication_version_job=job;publication_version_step=step
  }
 }
 if(n!=1 || raw!~/^(yes|true|no|false)$/)fail("one explicit raw decision from a reviewed version step is required")
 return raw~/^(yes|true)$/
}
function publication_case_category(github,decision, event,pull,head,repo,fork) {
 if(case_event=="push") {
  if(case_ref=="refs/heads/main")return decision?"main-shipping":"main-idle"
  if(!decision)return "other"
  if(case_ref~/^refs\/tags\/.+/)return "tag-push"
  if(case_ref~/^refs\/heads\/.+/)return "branch-push"
 }
 if(case_event=="workflow_dispatch") {
  if(!decision)return "idle-dispatch"
  return case_ref=="refs/heads/main"?"release-dispatch":"other-ref-dispatch"
 }
 if(!decision)return "other"
 if(case_event=="pull_request") {
  event=required_member(github,"event","map");pull=required_member(event,"pull_request","map")
  head=required_member(pull,"head","map");repo=required_member(head,"repo","map")
  fork=truth(required_member(repo,"fork","boolean"));return fork?"fork-pr":"private-pr"
 }
 if(case_event=="pull_request_target")return "privileged-pr"
 if(case_event=="schedule")return "scheduled"
 return "other"
}
function publication_case( github,decision,expected,authorized,healthy,i,j,key,role,parts,job,step,proof,smoke_parts,ran,pub_bad,smoke_bad) {
 if(!(enc(case_name) in publication_trigger))fail("publication scenario lacks actual trigger applicability")
 github=required_member(case_context,"github","map");decision=release_decision();healthy=healthy_publication_case()
 if(case_event~/^(push|workflow_dispatch)$/ && case_ref!~/^refs\/(heads|tags)\/.+/)fail("publication case requires a concrete branch or tag ref")
 if(case_event=="pull_request" && case_ref!~/^refs\/pull\/[1-9][0-9]*\/merge$/)fail("pull request publication case requires its merge ref")
 if(case_event=="pull_request_target" && case_ref!="refs/heads/" values[required_member(github,"base_ref","string")])
  fail("privileged pull request publication case requires its base ref")
 expected=publication_trigger[enc(case_name)]=="yes" && decision &&
  (case_event=="workflow_dispatch" || (case_event=="push" && case_ref=="refs/heads/main"))
 authorized=expected && operation_succeeded(publication_version_job,publication_version_step)
 if(healthy)seen_publication_category[publication_case_category(github,decision)]=1
 if(healthy && expected && !authorized) {
  emit_verdict("publish-eligible",publication_version_job "/" publication_version_step,"fail","the reviewed version decision did not execute before this authorized run");pub_bad=1
 }
 for(i=0;i<operation_count;i++) {
  key=operation_order[i];role=operation_role[key];split(key,parts,SUBSEP);job=parts[1];step=parts[2]
  if(!step_selected[case_index,job,step])continue
  if(role~/^(sign|publish)$/ && !authorized) {
   emit_verdict("publish-eligible",job "/" step,"fail",role " ran without an eligible trigger and positive version decision");pub_bad=1
  }
  if(role=="modern-smoke" && !authorized) {
   emit_verdict("smoke-only-publishing",job "/" step,"fail","modern smoke ran without publication authorization");smoke_bad=1
  }
  if(role!="publish" || !authorized)continue
  ran=1
  if(step_actual_outcomes[case_index,job,step]=="success")covered_eligible_publish[key]=1
  for(j=0;j<operation_count;j++) {
   proof=operation_order[j];if(operation_role[proof]!="modern-smoke")continue
   split(proof,smoke_parts,SUBSEP)
   if(!precedes(smoke_parts[1],smoke_parts[2],job,step) || !operation_succeeded(smoke_parts[1],smoke_parts[2])) {
    emit_verdict("smoke-only-publishing",job "/" step,"fail","publication did not depend on successful required modern smoke");smoke_bad=1
   }
  }
 }
 if(healthy && authorized && !ran) {
  emit_verdict("publish-eligible","-","fail","an authorized healthy scenario did not reach a reviewed publisher");pub_bad=1
  for(i=0;i<operation_count;i++) {
   key=operation_order[i];if(operation_role[key]!="modern-smoke")continue
   split(key,parts,SUBSEP)
   if(!operation_succeeded(parts[1],parts[2])) {
    emit_verdict("smoke-only-publishing",parts[1] "/" parts[2],"fail","modern smoke did not run in an authorized healthy case");smoke_bad=1
   }
  }
 }
 if(!pub_bad)emit_verdict("publish-eligible","-","pass","signing and publishing follow the source trigger and reviewed decision")
 if(role_count["modern-smoke"] && !smoke_bad)emit_verdict("smoke-only-publishing","-","pass","modern smoke follows publication authorization and precedes eligible publishing")
}
function publication_coverage( categories,n,i,key,parts) {
 n=split("main-shipping main-idle branch-push tag-push private-pr fork-pr privileged-pr scheduled release-dispatch other-ref-dispatch idle-dispatch",categories," ")
 for(i=1;i<=n;i++)if(!seen_publication_category[categories[i]])fail("missing healthy publication scenario " categories[i])
 for(i=0;i<operation_count;i++) {
  key=operation_order[i];if(operation_role[key]!="publish" || covered_eligible_publish[key])continue
  split(key,parts,SUBSEP);fail("missing authorized successful publication scenario for " parts[1] "/" parts[2])
 }
}
