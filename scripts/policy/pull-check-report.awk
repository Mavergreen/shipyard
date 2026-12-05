# platform: host-agnostic
# spec: tests/policy-pull-check-report-test.sh -- identical current base, head, context, App and check/job identity support the observed gate.
BEGIN {FS="\t";OFS="\t";context=ENVIRON["CHECK_REPORT_CONTEXT"]}
function value(path) {return K[path]=="scalar" && T[path]=="string" ? sprintf("%s",V[path]) : ""}
# spec: tests/policy-pull-check-report-test.sh -- compare provider IDs as digits so adjacent large IDs remain distinct.
function id(path) {return K[path]=="scalar" && T[path]=="number" && V[path]~/^[1-9][0-9]*$/ ? sprintf("%s",V[path]) : ""}
function hex(s,n) {return length(s)==n && s~/^[0-9a-f]+$/}
function report(status,observed,remedy) {
 print "schema","shipyard-policy/v1"
 print "identity","scope","fleet-supplied-classic-pr-check"
 print "identity","execution-authority","none"
 print "identity","repository",repository
 print "identity","input-sha256",input_sha
 print "identity","policy-sha256",policy_sha
 print "identity","reported-generation-time",generated
 print "result","branch-checks-real",status,"https://github.com/" repository "/pull/" pull,observed,remedy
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
