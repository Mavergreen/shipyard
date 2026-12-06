# platform: host-agnostic
# spec: tests/policy-remote-test.sh -- validate the entire observation frame before evaluating any row.
BEGIN {FS="\t";for(byte=1;byte<256;byte++)ordinal[sprintf("%c",byte)]=byte}
function fail(s) {print "policy-remote: " FNR ": " s > "/dev/stderr";bad=1}
function utf8(s, i,b,n,min,remaining,j,c) {
 for(i=1;i<=length(s);i++) {
  b=ordinal[substr(s,i,1)];if(b<128)continue
  if(b>=194 && b<=223) {remaining=1;n=b-192;min=128}
  else if(b>=224 && b<=239) {remaining=2;n=b-224;min=2048}
  else if(b>=240 && b<=244) {remaining=3;n=b-240;min=65536}
  else return 0
  for(j=1;j<=remaining;j++) {c=ordinal[substr(s,++i,1)];if(c<128 || c>191)return 0;n=n*64+c-128}
  if(n<min || n>1114111 || (n>=55296 && n<=57343))return 0
 }
 return 1
}
function field(s,t) {t=s;gsub(/%25|%09|%0A|%0D/,"",t);return t !~ /%|[\r\001-\010\013\014\016-\037]/ && utf8(s)}
NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-remote/v1")fail("unsupported schema");next}
{
 if(done) {fail("data after completion");next}
 if($1=="end") {if(NF!=2 || $2!~/^(0|[1-9][0-9]*)$/ || $2+0!=count)fail("wrong completion count");done=1;next}
 count++;for(i=1;i<=NF;i++)if(!field($i))fail("invalid field")
 if($1=="identity") {
  if(NF!=3 || $3=="" || ids[$2]++)fail("invalid identity")
  if($2!~/^(kind|policy-version|repository|source-revision|source-sha256)$/)fail("unknown identity")
  values[$2]=$3;next
 }
 if($1=="desired") {
  if(NF!=7 || $2!~/^[a-z][a-z0-9-]*$/ || $3=="" || $5=="" || $6=="" || $7=="")fail("invalid requirement")
  if($4!~/^github-(automerge|required-checks|actions-policy|secret-eligibility|secret-runtime|app-access|package-access|topics|repository-visibility|organization-secret-shadowing)$/)fail("unknown capability")
  if($4=="github-automerge" || $4=="github-actions-policy" || $4=="github-app-access") {
   if($6!="repository")fail("invalid repository settings requirement")
   settings_subject[$3]=1
  }
  if($4=="github-secret-eligibility") {
   if($6!="repository")fail("invalid repository secret eligibility requirement")
   secret_eligibility_subject[$3]=1
  }
  if($4=="github-repository-visibility" || $2=="repo-public") {
   if($4!="github-repository-visibility" || $2!="repo-public" || $5!="public" || $6!="repository")fail("invalid public repository requirement")
   visibility_subject[$3]=1
  }
  if($4=="github-organization-secret-shadowing" || $2=="org-secret-only") {
   if($4!="github-organization-secret-shadowing" || $2!="org-secret-only" || $5!="MAVERICKS_VM_KEY,PINS_BOT_PRIVATE_KEY,SPARKLE_PRIVATE_KEY" || $6!="repository")fail("invalid organization secret shadowing requirement")
   shadow_subject[$3]=1
  }
  if($2=="github-required-checks" && $5=="no-workflows-at-selected-revision") {
   if($4!="github-required-checks" || $6!="repository")fail("invalid source-only required-check requirement")
   absence_subject[$3]=1
  }
  if($2=="remote-audit") {
   if($4!="github-required-checks" || index($5,"declared-contexts:")!=1 || $6!="repository")fail("invalid remote settings audit requirement")
   audit_subject[$3]=1
  }
  if($2=="settled-required") {
   if($4!="github-required-checks" || $5!="ingredients-settled" || $6!="repository")fail("invalid settled status requirement")
   settled_subject[$3]=1
  }
  if($4=="github-topics" || $2~/^(github-topics|repository-family-topics|repository-kind-topic|repository-topic-validity|repository-topics-exemption|repository-subject-topics)$/) {
   if($4!="github-topics" || $2!~/^(github-topics|repository-family-topics|repository-kind-topic|repository-topic-validity|repository-topics-exemption|repository-subject-topics)$/ || $5!="valid" || $6!="repository")fail("invalid topic requirement")
   if(topic_subject!="" && topic_subject!=$3)fail("inconsistent topic subject")
   topic_subject=$3;topic_rule[$2]=1
  }
  k=$2 SUBSEP $3;if(req[k]++)fail("duplicate requirement");revisions[k]=$7;nr++;next
 }
 if($1=="observation") {
  if(NF!=8 || $4=="" || $7=="" || $8!~/^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/)fail("invalid observation")
  if($5!~/^(observed|missing|cannot-read|denied|transient|unsupported-token)$/)fail("invalid observation status")
  k=$2 SUBSEP $3;if(obs[k]++)fail("duplicate observation");facts[k]=$4 SUBSEP $5 SUBSEP $6 SUBSEP $7 SUBSEP $8;next
 }
 fail("unknown record")
}
END {
 if(!done || !nr)fail("incomplete input")
 for(subject in shadow_subject)if(subject!=values["repository"])fail("wrong organization secret shadowing subject")
 for(subject in absence_subject)if(subject!=values["repository"])fail("wrong source-only required-check subject")
 for(subject in audit_subject)if(subject!=values["repository"])fail("wrong remote settings audit subject")
 for(subject in settled_subject)if(subject!=values["repository"])fail("wrong settled status subject")
 if(topic_subject!="" && topic_subject!=values["repository"])fail("wrong topic subject")
 for(rule in topic_rule) {
  k=rule SUBSEP topic_subject
  if(k in facts) {
   if(topic_facts!="" && topic_facts!=facts[k])fail("conflicting observations of the same topic set")
   topic_facts=facts[k]
  }
 }
 for(subject in settings_subject)if(subject!=values["repository"])fail("wrong repository settings subject")
 for(subject in secret_eligibility_subject)if(subject!=values["repository"])fail("wrong repository secret eligibility subject")
 for(subject in visibility_subject)if(subject!=values["repository"])fail("wrong public repository subject")
 if(!github_repository_valid(values["repository"]))fail("invalid GitHub repository identity")
 if(length(values["source-sha256"])!=64 || values["source-sha256"]!~/^[0-9a-f]+$/)fail("invalid source digest")
 if(values["kind"]!="observations" || values["policy-version"]!=version)fail("wrong policy identity")
 n=0;for(k in ids)n++;if(n!=5)fail("missing identity")
 for(k in obs)if(!req[k])fail("observation without requirement")
 for(k in req)if(revisions[k]!=values["source-revision"])fail("wrong requirement revision")
 exit bad?2:0
}
