# platform: host-agnostic
# spec: tests/lifecycle-preflight-test.sh -- closed proposal/observation frames contain planning metadata, never approval authority.
BEGIN {FS="\t";now=ENVIRON["SHIPYARD_LIFECYCLE_NOW"]}
function field(s,t) {t=s;gsub(/%25|%09|%0A|%0D/,"",t);return t !~ /%|[\r\001-\010\013\014\016-\037]/}
function sha(s) {return (length(s)==40 || length(s)==64) && s~/^[a-f0-9]+$/}
function number(s) {return s~/^[1-9][0-9]*$/}
function ref(s) {return s~/^refs\/[A-Za-z0-9._\/-]+$/}
function head_branch(s) {return s!="" && s!~/%09|%0A|%0D/}
function actor(s) {return s~/^[A-Za-z0-9_-]+(\[bot\])?$/}
FNR==1 {
 s=(FILENAME==ARGV[1]?"proposal":"observation")
 want=(s=="proposal"?"shipyard-lifecycle-proposal/v1":"shipyard-lifecycle-observation/v1")
 if(NF!=2 || $1!="schema" || $2!=want)bad=1
 files[s]++;next
}
{
 if(done[s])bad=1
 if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n[s])bad=1;done[s]=1;next}
 n[s]++
 for(i=1;i<=NF;i++)if(!field($i))bad=1
 if($1=="identity") {
  if(NF!=3 || seen[s,$2]++)bad=1
  key=$2;v=$3
  if(key=="repository") {if(v!~/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/)bad=1}
  else if(key=="repository-id") {if(!number(v))bad=1}
  else if(key=="ref") {if(!ref(v))bad=1}
  else if(key=="revision" || (s=="proposal" && key=="base-revision")) {if(!sha(v))bad=1}
  else if(s=="proposal" && key=="snapshot-sha256") {if(length(v)!=64 || v!~/^[a-f0-9]+$/)bad=1}
  else if(s=="proposal" && key=="operation") {if(v!~/^(setup|push|release|review)$/)bad=1}
  else if(s=="proposal" && key=="mutation-scope") {if(v!~/^(github-setup|git-push|release-publish|review-record)$/)bad=1}
  else if(s=="observation" && key=="sampled-at") {if(v!~/^[1-9][0-9]*$/ || length(v)>10 || v+0>now+0 || now-v>300)bad=1}
  else bad=1
  identity[s,key]=v
 } else if(s=="observation" && $1=="coverage") {
  if(NF!=3 || $2!~/^(pulls|issues|runs|releases)$/ || coverage_seen[$2]++ || $3!~/^(complete|cannot-read|denied|transient|unsupported-token)$/)bad=1
  coverage[$2]=$3
 } else if(s=="observation" && $1~/^(pull|issue|run|run-head|release)$/) {
  if(!number($2) || item_seen[($1~/^run/?"run":$1),$2]++)bad=1
  if($1=="pull") {if(NF!=7 || !actor($3) || $4=="" || !sha($6) || !ref($7))bad=1}
  else if($1=="issue") {if(NF!=5 || !actor($3) || $4=="")bad=1}
  else if($1=="release") {if(NF!=2)bad=1;release_items++}
  else if(NF!=7 || $3!~/^(queued|in_progress|waiting|requested|pending|completed)$/ || $4!~/^[a-z_]+$/ || ($1=="run"?!ref($5):!head_branch($5)) || !sha($6) || $7!~/^[.]github\/workflows\/[^\/]+[.](yml|yaml)$/)bad=1
  rows[++items]=$0
  if($1~/^(pull|issue)$/) {item_kind[items]=$1;item_number[items]=$2;item_url[items]=$5}
 } else bad=1
}
END {
 split("operation repository repository-id ref base-revision revision snapshot-sha256 mutation-scope",pk," ")
 for(i=1;i<=8;i++)if(seen["proposal",pk[i]]!=1)bad=1
 split("repository repository-id ref revision sampled-at",ok," ")
 for(i=1;i<=5;i++)if(seen["observation",ok[i]]!=1)bad=1
 split("pulls issues runs",ck," ");for(i=1;i<=3;i++)if(coverage_seen[ck[i]]!=1)bad=1
 if(release_items && coverage["releases"]!="complete")bad=1
 if(files["proposal"]!=1 || files["observation"]!=1 || !done["proposal"] || !done["observation"])bad=1
 for(i=1;i<=3;i++) {key=(i==1?"repository":i==2?"repository-id":"ref");if("x" identity["proposal",key]!="x" identity["observation",key])bad=1}
 if("x" identity["proposal","base-revision"]!="x" identity["observation","revision"])bad=1
 scope=(identity["proposal","operation"]=="setup"?"github-setup":identity["proposal","operation"]=="push"?"git-push":identity["proposal","operation"]=="release"?"release-publish":"review-record")
 if(identity["proposal","mutation-scope"]!=scope)bad=1
 for(i=1;i<=items;i++)if(item_kind[i]!="") {
  url="https://github.com/" identity["proposal","repository"] "/" (item_kind[i]=="pull"?"pull":"issues") "/" item_number[i]
  if("x" item_url[i]!="x" url)bad=1
 }
 if(bad) {print "lifecycle-preflight: invalid, stale, incomplete or mismatched planning input" > "/dev/stderr";exit 2}
 for(i=1;i<=8;i++)print "proposal\t" pk[i] "\t" identity["proposal",pk[i]]
 for(i=1;i<=5;i++)print "observation\t" ok[i] "\t" identity["observation",ok[i]]
 for(i=1;i<=3;i++)print "coverage\t" ck[i] "\t" coverage[ck[i]]
 if(coverage_seen["releases"])print "coverage\treleases\t" coverage["releases"]
 for(i=1;i<=items;i++)print rows[i]
}
