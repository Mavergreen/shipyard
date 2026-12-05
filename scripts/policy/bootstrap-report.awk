# platform: BSD and GNU awk.
# spec: tests/policy-bootstrap-before-main-test.sh -- join both before-main observations and exact local workflow coverage without a provider writer.
BEGIN { FS="\t"; root="$"; ref=ENVIRON["BOOTSTRAP_REF"]; repo=tolower(ENVIRON["BOOTSTRAP_REPO"]) }
FILENAME==ARGV[1] { digest[$1]=$2; applicable[$1]=$3; next }
$1=="scalar" { type[$2]=$3; value[$2]=$4 }
$1=="map" || $1=="list" { type[$2]=$1 }
($1=="map" || $1=="list" || $1=="scalar") && $2~/^\$\/workflows\/[0-9]+$/ { workflow_row[$2]=1 }
($1=="map" || $1=="list" || $1=="scalar") && $2~/^\$\/workflows\/[0-9]+\/successful_jobs\/[0-9]+$/ {
 parent=$2;sub(/\/successful_jobs\/[0-9]+$/,"",parent)
 if($1!="scalar" || !positive($4) || $3!="number" || job_seen[$4]++) invalid_job[parent]=1
 job_count[parent]++
}
function exact(path, kind, wanted) {
 return type[path]==kind && ("v" value[path])==("v" wanted)
}
function positive(v) {
 return v~/^[1-9][0-9]*$/ && length(v)<=19 && (length(v)<19 || ("v" v)<=("v9223372036854775807"))
}
function dateval(v) { return positive(v) && length(v)<=12 }
function issue(text) { print text; exit 2 }
function same_scope(path) {
 return exact(path "/repository_id","number",value[root "/repository_id"]) &&
  exact(path "/ref","string",ref) && exact(path "/revision","string",revision) &&
  type[path "/repository"]=="string" && tolower(value[path "/repository"])==repo
}
function ref_sample(path) {
 return type[path]=="map" && exact(path "/repository_id","number",value[root "/repository_id"]) &&
  exact(path "/bootstrap_ref","string",ref) && exact(path "/revision","string",revision) &&
  exact(path "/main_present","boolean","false")
}
END {
 if(phase=="header") {
  if(!exact(root "/schema","string","fleet/v1") || !exact(root "/command","string","preflight") ||
     !exact(root "/bootstrap_evidence_kind","string","before-main/v1") ||
     !exact(root "/execution_authority","string","none") || !same_scope(root) ||
     !positive(value[root "/repository_id"]) || type[root "/workflows"]!="list")
   issue("the supplied Fleet bootstrap report does not match this repository source and ref")
  before=root "/before_refs";after=root "/after_refs"
  if(!ref_sample(before) || !ref_sample(after) || type[before "/default_ref"]!="string" ||
     !exact(after "/default_ref","string",value[before "/default_ref"]))
   issue("main absence and the exact bootstrap head are not attested by both complete branch samples")
  start=value[root "/collection_started_epoch"];finish=value[root "/collection_finished_epoch"]
  if(type[root "/collection_started_epoch"]!="number" || type[root "/collection_finished_epoch"]!="number" ||
     !dateval(start) || !dateval(finish) || !dateval(now) || start+0>finish+0 ||
     finish+0>now+0 || now-start>600)
   issue("the reported collection time is stale future or incomplete")
  printf "%s\t%s\t%s\n", value[before "/default_ref"], value[root "/repository_id"], finish
  exit
 }
 for(row in workflow_row) {
  path=value[row "/workflow"]
  if(type[row]!="map" || !same_scope(row) || type[row "/workflow"]!="string" || !(path in digest) ||
     actual[path]++ || !exact(row "/workflow_sha256","string",digest[path]))
   issue("the supplied rows do not match the complete committed workflow inventory")
  if(applicable[path]=="no") {
   if(!exact(row "/status","string","not-applicable") ||
      !exact(row "/reason","string","workflow-excludes-bootstrap-push") ||
      type[row "/run_id"]!="" || type[row "/run_attempt"]!="" || type[row "/successful_jobs"]!="")
    issue("an excluded pre-main push workflow carries unexpected run evidence")
  } else {
   if(!exact(row "/status","string","pass") || !exact(row "/reason","string","matching-bootstrap-push-succeeded"))
    issue("an applicable pre-main push workflow did not have a successful current run")
   id=value[row "/run_id"]; attempt=value[row "/run_attempt"]
   if(type[row "/run_id"]!="number" || !positive(id) || run_seen[id]++ ||
      type[row "/run_attempt"]!="number" || !positive(attempt) ||
      type[row "/successful_jobs"]!="list" || !job_count[row] || invalid_job[row])
    issue("an applicable pre-main push workflow lacks a distinct run attempt and successful jobs")
   passed++
  }
 }
 for(path in digest) if(actual[path]!=1) issue("the supplied rows do not cover the complete committed workflow inventory")
 if(!passed) issue("no committed workflow applies to this pre-main push")
 if(!exact(root "/status","string","pass") ||
    !exact(root "/reason","string","applicable-bootstrap-workflows-succeeded"))
  issue("the supplied workflow coverage did not report complete success")
}
