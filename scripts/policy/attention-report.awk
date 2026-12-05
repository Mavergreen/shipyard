# platform: host-agnostic
# spec: tests/policy-attention-report-test.sh -- a draft must bind to a single open-work locator named in the selected repository.
BEGIN {FS="\t";OFS="\t";repo=repository;sub(/^.*\//,"",repo)}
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
 if(kind!~/^(cannot-read|stuck-pr|red-workflow|needs-reply|retry-in-progress)$/)refuse("unknown finding kind")
}
function add_draft( number,prefix) {
 prefix=repo "#"
 if(index(item,prefix)!=1)refuse("draft item is outside the selected repository")
 number=substr(item,length(prefix)+1)
 prefix="https://github.com/" repository
 if(number!~/^[1-9][0-9]*$/ || (locator!=prefix "/issues/" number && locator!=prefix "/pull/" number))
  refuse("draft locator is outside the selected repository")
 if(draft_seen[number]++ || why=="" || remedy!~/^Suggested reply: .+/ || remedy~/%09|%0A|%0D/)
  refuse("invalid or duplicate reply draft")
 drafts[++n]="result\treply-suggested-only\tpass\t" locator "\t" why "\t" remedy
}
$1~/^(map|list|scalar)$/ {
 K[$2]=$1;T[$2]=$3;V[$2]=$4
 if($2=="$" || $2~/^\$\/(schema|command|generated|checked|findings)$/ ||
    $2~/^\$\/checked\/(repos|prs|issues|runs)$/ ||
    $2~/^\$\/findings\/[0-9]+(\/(repo|item|url|kind|since|why|fix))?$/)next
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
  if(kind=="needs-reply" && actor_repo==repo)add_draft()
 }
 print "schema","shipyard-policy/v1"
 print "identity","scope","fleet-attention-report-observations"
 print "identity","execution-authority","none"
 print "identity","repository",repository
 print "identity","input-sha256",input_sha
 print "identity","policy-sha256",policy_sha
 print "identity","reported-generation-time",generated
 for(i=1;i<=n;i++)print drafts[i]
 if(unread || !n) {
  reason=unread?"Fleet reports unreadable evidence for this repository":"Fleet output contains no draft for this repository"
  print "result","reply-suggested-only","blocked",repository,reason,"Review a current authenticated Fleet observation"
 }
 print "end",6+n+((unread || !n)?1:0)
 exit (unread || !n)?2:0
}
