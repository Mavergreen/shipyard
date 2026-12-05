# platform: host-agnostic
# spec: tests/policy-attention-report-test.sh -- a draft must bind to a single open-work locator named in the selected repository.
BEGIN {
 FS="\t";OFS="\t";repo=repository;sub(/^.*\//,"",repo)
 rule=(finding=="renovate-diagnosis"?"stuck-renovate-diagnosed":"reply-suggested-only")
}
function refuse(message) {print "attention-report: " message > "/dev/stderr";exit 2}
function require(path,kind) {if(K[path]!=kind)refuse("missing or invalid " path)}
function string_field(path) {require(path,"scalar");if(T[path]!="string")refuse("invalid string at " path);return V[path]}
function count_field(path) {require(path,"scalar");if(T[path]!="number" || V[path]!~/^(0|[1-9][0-9]*)$/)refuse("invalid count at " path)}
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
function add_finding( number,prefix,pull) {
 prefix=repo "#"
 if(index(item,prefix)!=1)refuse("finding item is outside the selected repository")
 number=substr(item,length(prefix)+1)
 prefix="https://github.com/" repository
 pull=(locator==prefix "/pull/" number)
 if(number!~/^[1-9][0-9]*$/ || (!pull && (kind!="needs-reply" || locator!=prefix "/issues/" number)))
  refuse("finding locator is outside the selected repository")
 if(finding_seen[number]++ || why=="" || remedy=="" || remedy~/%09|%0A|%0D/ ||
    (kind=="needs-reply" && remedy!~/^Suggested reply: .+/))
  refuse("invalid or duplicate finding")
 records[++n]="result\t" rule "\tpass\t" locator "\t" why "\t" remedy
}
$1~/^(map|list|scalar)$/ {
 K[$2]=$1;T[$2]=$3;V[$2]=$4
 if($2=="$" || $2~/^\$\/(schema|command|generated|checked|findings)$/ ||
    $2~/^\$\/checked\/(repos|prs|issues|runs)$/ ||
    $2~/^\$\/findings\/[0-9]+(\/(repo|item|url|kind|since|why|fix|pull_request_author|blocker))?$/)next
 bad=1
}
END {
 if(bad)refuse("unknown Fleet report field")
 require("$","map")
 if(string_field("$/schema")!="fleet/v1" || string_field("$/command")!="attention")refuse("expected Fleet attention output")
 generated=string_field("$/generated")
 if(length(generated)!=20 || generated!~/^[0-9-]+T[0-9:]+Z$/)refuse("invalid Fleet generation time")
 require("$/checked","map");require("$/findings","list")
 count_field("$/checked/repos");count_field("$/checked/prs");count_field("$/checked/issues");count_field("$/checked/runs")
 for(i=0;("$/findings/" i) in K;i++) {
  finding_fields("$/findings/" i)
  if(kind=="cannot-read" && (actor_repo==repo || actor_repo==""))unread=1
  if(actor_repo!=repo)continue
  if(finding=="reply-draft" && kind=="needs-reply")add_finding()
  if(finding=="renovate-diagnosis" && kind=="stuck-pr" && author=="renovate[bot]" &&
     blocker~/^(failed-current-head-check|merge-conflict)$/)add_finding()
 }
 print "schema","shipyard-policy/v1"
 print "identity","scope","fleet-attention-report-observations"
 print "identity","execution-authority","none"
 print "identity","repository",repository
 print "identity","input-sha256",input_sha
 print "identity","policy-sha256",policy_sha
 print "identity","reported-generation-time",generated
 for(i=1;i<=n;i++)print records[i]
 if(unread || !n) {
  reason=unread?"Fleet reports unreadable evidence for this repository":"Fleet output contains no matching finding for this repository"
  print "result",rule,"blocked",repository,reason,"Review a current authenticated Fleet observation"
 }
 print "end",6+n+((unread || !n)?1:0)
 exit (unread || !n)?2:0
}
