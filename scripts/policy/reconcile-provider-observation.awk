# platform: host-agnostic
# spec: tests/policy-reconcile-provider-observation-test.sh -- validate copied provider metadata and the complete supported page chain before emitting safe counts.
BEGIN { FS="\t" }
function number(path) {return type[path]=="number" && value[path]~/^[1-9][0-9]*$/}
function exact(path, expected_type, expected_value) {
 return type[path]==expected_type && ("value:" value[path])==("value:" expected_value)
}
function page_url(path, page, expected_name, expected_id) {
 expected_name="https://api.github.com/repos/" request["repository"] "/releases?per_page=100&page=" page
 expected_id="https://api.github.com/repositories/" request["repository_id"] "/releases?per_page=100&page=" page
 return value[path "/url"]==expected_name || (page>1 && value[path "/url"]==expected_id)
}
FILENAME==ARGV[1] && mode=="transcript" {request[$1]=$2;next}
$1~/^(map|list|scalar)$/ {kind[$2]=$1;type[$2]=$3;value[$2]=$4}
END {
 if(mode=="request") {
  if(kind["$"]!="map" || !exact("$/schema","string","shipyard-reconcile-provider-request/v1") ||
     type["$/repository"]!="string" || !github_repository_valid(value["$/repository"]) ||
     type["$/account"]!="string" || value["$/account"]!~/^[A-Za-z0-9][A-Za-z0-9-]*$/ ||
     !exact("$/event","string","workflow_dispatch") || type["$/ref"]!="string" ||
     value["$/ref"]!~/^refs\/heads\/[A-Za-z0-9._\/-]+$/ || type["$/sha"]!="string" ||
     value["$/sha"]!~/^[0-9a-f]+$/ || length(value["$/sha"])!=40)exit 2
  n=split("account_id owner_id repository_id run_id run_attempt",keys," ")
  for(i=1;i<=n;i++)if(!number("$/" keys[i]))exit 2
  n=split("account account_id owner_id repository repository_id event ref sha run_id run_attempt",keys," ")
  for(i=1;i<=n;i++)print keys[i] "\t" value["$/" keys[i]]
  exit
 }
 if(mode!="transcript" || kind["$"]!="map" || !exact("$/schema","string","shipyard-reconcile-provider-stub/v1"))exit 2
 if(!exact("$/account/type","string","User") || !exact("$/account/login","string",request["account"]) ||
    !exact("$/account/id","number",request["account_id"]) ||
    !exact("$/repository/full_name","string",request["repository"]) ||
    !exact("$/repository/id","number",request["repository_id"]) ||
    !exact("$/repository/owner/id","number",request["owner_id"]) ||
    !exact("$/run/id","number",request["run_id"]) || !exact("$/run/run_attempt","number",request["run_attempt"]) ||
    !exact("$/run/event","string",request["event"]) || !exact("$/run/head_sha","string",request["sha"]) ||
    !exact("$/run/head_branch","string",substr(request["ref"],12)) ||
    !exact("$/run/repository/id","number",request["repository_id"]) ||
    !exact("$/run/head_repository/id","number",request["repository_id"]))exit 2
 if(!exact("$/completed","boolean","true") || kind["$/pages"]!="list")exit 3
 for(i=0;((path="$/pages/" i) in kind);i++) {
  if(terminal || kind[path]!="map" || !exact(path "/status","number","200") ||
     type[path "/url"]!="string" || !page_url(path,i+1) || (i && value[path "/url"]!=next_url) ||
     kind[path "/body"]!="list")exit 3
  if(exact(path "/next","null","null"))terminal=1
  else if(type[path "/next"]=="string")next_url=value[path "/next"]
  else exit 3
  for(j=0;((entry=path "/body/" j) in kind);j++) {
   tag=value[entry "/tag_name"];id=value[entry "/id"]
   if(j>=100 || kind[entry]!="map" || !number(entry "/id") || ids["id:" id]++ ||
      type[entry "/tag_name"]!="string" || tag!~/^[A-Za-z0-9][A-Za-z0-9._+\/-]*$/ ||
      type[entry "/draft"]!="boolean" || type[entry "/body"]!~/^(string|null)$/)exit 4
   if(value[entry "/draft"]=="false") {
    if(tags[tag]++)exit 4
    published++
   }
  }
 }
 if(!i || !terminal)exit 3
 print i "\t" published+0
}
