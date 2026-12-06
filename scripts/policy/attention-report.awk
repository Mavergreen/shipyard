# platform: host-agnostic
# spec: tests/policy-attention-report-test.sh -- a draft must bind to a single open-work locator named in the selected repository.
BEGIN {
 FS="\t";OFS="\t";repo=repository;sub(/^.*\//,"",repo)
 rule=(finding=="renovate-diagnosis"?"stuck-renovate-diagnosed":"reply-suggested-only")
}
function refuse(message) {print "attention-report: " message > "/dev/stderr";exit 2}
function require(path,kind) {if(K[path]!=kind)refuse("missing or invalid " path)}
function string_field(path) {require(path,"scalar");if(T[path]!="string")refuse("invalid string at " path);return V[path]}
function count_field(path) {
 require(path,"scalar")
 if(T[path]!="number" || V[path]!~/^(0|[1-9][0-9]*)$/)refuse("invalid count at " path)
 return V[path]
}
function finding_fields(path) {
 require(path,"map")
 actor_repo=string_field(path "/repo")
 item=string_field(path "/item")
 locator=string_field(path "/url")
 kind=string_field(path "/kind")
 since=string_field(path "/since")
 why=string_field(path "/why")
 remedy=string_field(path "/fix")
 author=((path "/pull_request_author") in K?string_field(path "/pull_request_author"):"")
 blocker=((path "/blocker") in K?string_field(path "/blocker"):"")
 if(kind!~/^(cannot-read|stuck-pr|red-workflow|needs-reply|retry-in-progress)$/)refuse("unknown finding kind")
}
# spec: tests/policy-attention-report-test.sh -- render the diagnosis from the typed evidence for the observed head.
function diagnosis_observation(path, head,base,check,check_head,name,nonblank,conclusion) {
 if(!(path in K))return ""
 require(path,"map")
 head=string_field(path "/head")
 base=string_field(path "/base")
 if(length(head)!=40 || head!~/^[0-9a-f]+$/ || base=="" || base~/%09|%0A|%0D/)return ""
 if(blocker=="merge-conflict") {
  if((path "/check_id") in K || (path "/check_head") in K || (path "/check_name") in K || (path "/conclusion") in K)return ""
  return "Fleet reports a merge conflict [head=" head ", base=" base "]"
 }
 count_field(path "/check_id")
 check=V[path "/check_id"]
 check_head=string_field(path "/check_head")
 name=string_field(path "/check_name")
 conclusion=string_field(path "/conclusion")
 nonblank=name
 gsub(/%09|%0A|%0D/,"",nonblank)
 if(check=="0" || check_head!=head || nonblank!~/[^[:space:]]/ ||
    (blocker=="failed-current-head-check" && conclusion!~/^(failure|timed_out)$/) ||
    (blocker=="workflow-approval-required" && conclusion!="action_required"))return ""
 return "Provider check " name " reported " conclusion " [head=" head ", base=" base ", check=" check "]"
}
# spec: tests/policy-attention-report-test.sh -- quote marks and whitespace alone supply no reply text.
function has_reply_draft(text) {
 if(!sub(/^Suggested reply: /,"",text))return 0
 gsub(/"|“|”/,"",text)
 return text~/[^[:space:]]/
}
function add_finding(observed, number,prefix,pull) {
 prefix=repo "#"
 if(index(item,prefix)!=1)refuse("finding item is outside the selected repository")
 number=substr(item,length(prefix)+1)
 prefix="https://github.com/" repository
 pull=(locator==prefix "/pull/" number)
 if(number!~/^[1-9][0-9]*$/ || (!pull && (kind!="needs-reply" || locator!=prefix "/issues/" number)))
  refuse("finding locator is outside the selected repository")
 if(finding_seen[number]++ || observed=="" || remedy=="" || remedy~/%09|%0A|%0D/ ||
    (kind=="needs-reply" && !has_reply_draft(remedy)))
  refuse("invalid or duplicate finding")
 # spec: tests/policy-attention-report-test.sh -- the PR list supplies diagnoses and the issues list supplies drafts.
 if(kind=="stuck-pr")selected_pulls++
 else if(!pull)selected_issues++
 records[++n]="result\t" rule "\tpass\t" locator "\t" observed "\t" remedy
}
$1~/^(map|list|scalar)$/ {
 K[$2]=$1;T[$2]=$3;V[$2]=$4
 if($2=="$" || $2~/^\$\/(schema|command|generated|checked|findings)$/ ||
    $2~/^\$\/checked\/(repos|prs|issues|runs)$/ ||
    $2~/^\$\/findings\/[0-9]+(\/(repo|item|url|kind|since|why|fix|pull_request_author|blocker))?$/ ||
    $2~/^\$\/findings\/[0-9]+\/blocker_evidence(\/(head|base|check_id|check_head|check_name|conclusion))?$/)next
 bad=1
}
END {
 if(bad)refuse("unknown Fleet report field")
 require("$","map")
 if(string_field("$/schema")!="fleet/v1" || string_field("$/command")!="attention")refuse("expected Fleet attention output")
 generated=string_field("$/generated")
 if(length(generated)!=20 || generated!~/^[0-9-]+T[0-9:]+Z$/)refuse("invalid Fleet generation time")
 require("$/checked","map");require("$/findings","list")
 checked_repos=count_field("$/checked/repos")
 checked_pulls=count_field("$/checked/prs")
 checked_issues=count_field("$/checked/issues")
 count_field("$/checked/runs")
 for(i=0;("$/findings/" i) in K;i++) {
  finding_fields("$/findings/" i)
  if(kind=="cannot-read" && (actor_repo==repo || actor_repo==""))unread=1
  if(actor_repo!=repo)continue
  if(finding=="reply-draft" && kind=="needs-reply")add_finding(why)
  if(finding=="renovate-diagnosis" && kind=="stuck-pr" && author=="renovate[bot]" &&
     blocker~/^(failed-current-head-check|merge-conflict|workflow-approval-required)$/) {
   observed=diagnosis_observation("$/findings/" i "/blocker_evidence")
   if(observed!="")add_finding(observed)
  }
 }
 inconsistent=(n && checked_repos==0) || selected_pulls>checked_pulls+0 || selected_issues>checked_issues+0
 if(inconsistent)n=0
 print "schema","shipyard-policy/v1"
 print "identity","scope","fleet-attention-report-observations"
 print "identity","execution-authority","none"
 print "identity","repository",repository
 print "identity","input-sha256",input_sha
 print "identity","policy-sha256",policy_sha
 print "identity","reported-generation-time",generated
 for(i=1;i<=n;i++)print records[i]
 if(unread || !n) {
  reason="Fleet output contains no matching finding for this repository"
  if(unread)reason="Fleet reports unreadable evidence for this repository"
  if(inconsistent)reason="Fleet checked observation totals cannot support these findings"
  print "result",rule,"blocked",repository,reason,"Review a current authenticated Fleet observation"
 }
 print "end",6+n+((unread || !n)?1:0)
 exit (unread || !n)?2:0
}
