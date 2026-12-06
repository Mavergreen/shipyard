# platform: host-agnostic
# spec: tests/policy-pull-check-report-test.sh -- identical current base, head, context, App and check/job identity support the observed gate.
BEGIN {
 FS="\t";OFS="\t";context=ENVIRON["CHECK_REPORT_CONTEXT"];step=ENVIRON["CHECK_REPORT_STEP"]
 build=(mode=="pull-build-report")
 rule=build?"pr-build-required":"branch-checks-real"
 scope=build?"fleet-supplied-pr-cmake-build":"fleet-supplied-classic-pr-check"
}
function value(path) {return K[path]=="scalar" && T[path]=="string" ? sprintf("%s",V[path]) : ""}
# spec: tests/policy-pull-check-report-test.sh -- compare provider IDs as digits so adjacent large IDs remain distinct.
function id(path) {return K[path]=="scalar" && T[path]=="number" && V[path]~/^[1-9][0-9]*$/ ? sprintf("%s",V[path]) : ""}
function hex(s,n) {return length(s)==n && s~/^[0-9a-f]+$/}
function report(status,observed,remedy) {
 print "schema","shipyard-policy/v1"
 print "identity","scope",scope
 print "identity","execution-authority","none"
 print "identity","repository",repository
 print "identity","input-sha256",input_sha
 print "identity","policy-sha256",policy_sha
 print "identity","reported-generation-time",generated
 print "result",rule,status,"https://github.com/" repository "/pull/" pull,observed,remedy
 print "end",7
 exit (status=="pass"?0:2)
}
$1~/^(map|list|scalar)$/ {K[$2]=$1;T[$2]=$3;V[$2]=$4}
END {
 generated=value("$/generated")
 if(length(generated)!=20 || generated!~/^[0-9-]+T[0-9:]+Z$/)generated="-"
 if(K["$"]!="map" || value("$/schema")!="fleet/v1" || value("$/command")!="preflight" ||
    value("$/execution_authority")!="none" || generated=="-" || ("$/operations" in K) ||
    value("$/repository")!=repository || id("$/repository_id")=="" || id("$/pull_number")!=pull ||
    context=="" || value("$/context")!=context || value("$/head_revision")!=head ||
    value("$/base_revision")!=base || !hex(value("$/test_merge"),40) ||
    value("$/state")!="observed-applicable-job" || value("$/reason")!="bound-current-pull-workflow-job")
  report("blocked","supplied report does not bind this open PR, head, base and context","collect a new Fleet preflight report for this exact pull request")
 job="$/jobs/0"
 app=id(job "/app_id")
 check=id(job "/check_id")
 run=id(job "/run_id")
 attempt=id(job "/run_attempt")
 if(K["$/jobs"]!="list" || K[job]!="map" || ("$/jobs/1" in K) ||
    value(job "/context")!=context || app=="" || check=="" || check!=id(job "/job_id") ||
    id(job "/check_suite_id")=="" || run=="" || attempt=="" ||
    value(job "/workflow")!~/^\.github\/workflows\/[A-Za-z0-9._-]+\.ya?ml$/ ||
    !hex(value(job "/workflow_sha256"),64))
  report("blocked","an exact applicable Actions job is unavailable","read the check, run and attempt for this exact pull request")
 if(build) {
  if(value("$/pull_request_author")!="renovate[bot]" || value("$/pull_request_author_type")!="Bot")
   report("blocked","the associated PR author is not a verified Renovate bot","collect a current Fleet preflight report for the Renovate pull request")
  if(!hex(workflow_sha,64) || workflow_sha!=value(job "/workflow_sha256"))
   report("blocked","the named direct build step is unavailable in the matching PR workflow","provide the exact committed workflow and observed product build step")
  job_outcome=value("$/attempt_evidence/job_conclusion")
  if(value("$/attempt_evidence/job_status")!="completed" || job_outcome!~/^(failure|success|timed_out)$/)
   report("blocked","the selected PR build job lacks a corroborated completed outcome","collect the current workflow job attempt")
  steps="$/attempt_evidence/steps"
  # spec: tests/policy-pr-build-report-test.sh -- Fleet reports one positive step number per job attempt row.
  for(i=0;((entry=steps "/" i) in K);i++) {
   observed_number=id(entry "/number")
   if(observed_number=="" || step_numbers["number-" observed_number]++)bad_step=1
   if(value(entry "/name")!=step)continue
   matches++
   number=observed_number;outcome=value(entry "/conclusion")
   if(value(entry "/status")!="completed" || outcome!~/^(failure|success|timed_out)$/ ||
      (job_outcome=="success" && outcome!="success"))bad_step=1
  }
  if(K[steps]!="list" || matches!=1 || bad_step)
   report("blocked","the named product build step has no unique corroborated outcome","read the actual build step from the current attempt")
  report("pass",context " step=" step " number=" number " conclusion=" outcome " job=" check " run=" run " attempt=" attempt " head=" head " base=" base,"-")
 }
 protection="$/classic_protection"
 if(K[protection]!="map" || value("$/protection_reason")!="same-current-app-bound-context" ||
    value(protection "/branch_revision")!=base || value(protection "/context")!=context ||
    id(protection "/app_id")!=app || value(protection "/enforcement")!~/^(non_admins|everyone)$/ ||
    value(protection "/locator")!="/repos/" repository "/branches/main")
  report("blocked","the abbreviated main protection does not bind the same context and App","read the current classic protection summary and require the named App context")
 conclusion=value("$/attempt_evidence/job_conclusion")
 if(K["$/attempt_evidence"]!="map" || value("$/attempt_evidence/job_status")!="completed" ||
    conclusion!~/^(success|failure|timed_out|action_required)$/)
  report("blocked","the selected job has no corroborated observed result","inspect the applicable current PR job attempt")
 report("pass",context " app=" app " job=" check " run=" run " attempt=" attempt " head=" head " base=" base " conclusion=" conclusion,"-")
}
