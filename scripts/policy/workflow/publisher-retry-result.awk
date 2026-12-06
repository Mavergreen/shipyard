# platform: host-agnostic
# spec: tests/policy-publisher-retry-test.sh -- validate the complete scenario stream before reporting results for every case.
BEGIN{FS="\t"}
FILENAME==ARGV[1] {
 key=$1 SUBSEP $2 SUBSEP $3
 if(NF!=4 || seen_expectations[key]++ || $3!~/^(0|[1-9][0-9]*)$/ || $4!~/^(success|failure|skipped|any)$/)invalid=1
 if(case_job[$1]!="" && case_job[$1]!=$2)invalid=1
 case_job[$1]=$2
 if($3+0>last_step[$1])last_step[$1]=$3+0
 wanted[key]=$4;case_count[$1]++;next
}
FNR==1 {
 if(NF!=2 || $1!="schema" || $2!="shipyard-workflow-evaluation/v1")invalid=1
 next
}
done {invalid=1;next}
$1=="end" {if(NF!=2 || $2!~/^[0-9]+$/ || $2!=total)invalid=1;done=1;next}
{
 total++
 if($1=="identity") {
  if(NF!=3 || identities[$2]++)invalid=1
  if($2=="model-sha256") {if($3!=model_hash)invalid=1}
  else if($2=="contexts-sha256") {if($3!=context_hash)invalid=1}
  else if($2!="scope" || $3!="steps")invalid=1
 } else if($1=="step") {
  key=$2 SUBSEP $3 SUBSEP $4
  if(NF!=7 || !($2 in case_count) || case_job[$2]!=$3 || $4!~/^(0|[1-9][0-9]*)$/ ||
     $4+0>last_step[$2] || seen_steps[key]++ || $5!~/^(success|failure|skipped)$/)invalid=1
  if(key in wanted) {
   tested[key]=1
   if(wanted[key]!="any" && $5!=wanted[key])failures[$2]="step " $4 " expected " wanted[key] " but observed " $5
  }
 } else if($1=="job") {
  if(NF!=5 || !($2 in case_count) || case_job[$2]!=$3 || seen_jobs[$2]++)invalid=1
 } else if($1!="reference" || NF!=7 || !($2 in case_count) || case_job[$2]!=$3)invalid=1
}
END {
 if(!done || identities["scope"]!=1 || identities["model-sha256"]!=1 || identities["contexts-sha256"]!=1)invalid=1
 for(key in wanted)if(!tested[key])invalid=1
 for(name in case_count) {
  if(seen_jobs[name]!=1)invalid=1
  if(rule=="version-rechecked") {
   if(name!~/^(verified-version|version-check-fails|target-checkout-fails|helper-checkout-fails)$/ ||
      case_count[name]<3 || case_count[name]!=last_step[name]+1)invalid=1
  } else if(rule=="existing-tag-refused") {
   if(name!~/^(free-tag|tag-refused|helper-checkout-fails)$/ ||
      case_count[name]<3 || case_count[name]!=last_step[name]+1)invalid=1
  } else if(rule=="notes-only-declared") {
   if(name!~/^(declared-notes-only|declaration-refused|target-checkout-fails|helper-checkout-fails)$/ ||
      case_count[name]<3 || case_count[name]!=last_step[name]+1)invalid=1
  } else if(rule=="release-assets-complete") {
   if(name~/^(requested-final-byte-replay|final-byte-replay-download-refused|final-byte-replay-readers-refused|final-byte-replay-refused)$/)has_replay_cases=1
   if(name!~/^(versioned-release-body|download-refused|asset-preparation-refused|requested-final-byte-replay|final-byte-replay-download-refused|final-byte-replay-readers-refused|final-byte-replay-refused)$/ ||
      case_count[name]<3 || case_count[name]!=last_step[name]+1)invalid=1
  } else if(case_count[name]!=6)invalid=1
  for(i=0;i<=last_step[name];i++)if(!seen_steps[name,case_job[name],i])invalid=1
  ncases++
 }
 expected_count=((rule=="version-rechecked" || rule=="notes-only-declared")?4:((rule=="release-assets-complete" || rule=="existing-tag-refused")?3:7))
 if(rule=="release-assets-complete" && has_replay_cases)expected_count=7
 if(invalid || ncases!=expected_count)exit 2
 for(name in case_count) {
  if(failures[name]!="") {print name "\tfail\t" failures[name];failed=1}
  else if(rule=="version-rechecked")print name "\tpass\tall expected checkout, version and publication outcomes observed"
  else if(rule=="existing-tag-refused")print name "\tpass\tall expected tag guard and publication outcomes observed"
  else if(rule=="notes-only-declared")print name "\tpass\tall expected declaration and publication outcomes observed"
  else if(rule=="release-assets-complete")print name "\tpass\tall expected artifact, assets and publication outcomes observed"
  else print name "\tpass\tall expected publishing and cleanup outcomes observed"
 }
 exit failed?1:0
}
