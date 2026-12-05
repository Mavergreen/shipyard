# platform: host-agnostic
# spec: tests/policy-linux-build-placement-test.sh -- walk actual same-run artifact sources, excluding consumers that only test the finished release.
BEGIN { FS=OFS="\t" }
function job_of(step) {sub(/\/steps\/[0-9]+$/,"",step);return step}
function job_name(path) {sub(/^.*\//,"",path);return path}
function identity(name) {return name~/^[A-Za-z0-9_][A-Za-z0-9_.-]*$/}
function good_action(action, organization, name, action_ref) {
 organization="actions/";name=action
 sub(/@.*/,"",name)
 action_ref=substr(action,length(name)+2)
 return (name==organization "upload-artifact" || name==organization "download-artifact") &&
        (action_ref~/^v[0-9]+([.][0-9]+)*$/ || (length(action_ref)==40 && action_ref~/^[0-9a-f]+$/))
}
function static_false(path, expression) {
 expression=value[path "/if"];gsub(/[ \t\r\n]/,"",expression)
 return expression=="false" || expression=="${{false}}"
}
function needs_success(job, condition, normalized) {
 if((job "/continue-on-error" in shape) && (type[job "/continue-on-error"]!="boolean" || value[job "/continue-on-error"]!="false"))
  return 0
 condition=value[job "/if"];normalized=condition;gsub(/[ \t\r\n]/,"",normalized)
 if(static_false(job))return 0
 if(normalized=="" || normalized=="success()" || normalized=="${{success()}}")return 1
 inspection=1;evaluate_expression(condition);inspection=0
 return !has_status
}
function dependency(job, source, key, i, next_job) {
 key=job SUBSEP source
 if(walk[key]++)return 0
 if(!needs_success(job))return 0
 if(value[job "/needs"]==source)return 1
 for(i=0;(job "/needs/" i) in shape;i++)
  if(value[job "/needs/" i]==source)return 1
 if(value[job "/needs"]!="" && dependency("$/jobs/" value[job "/needs"],source))return 1
 for(i=0;(job "/needs/" i) in shape;i++) {
  next_job=value[job "/needs/" i]
  if(dependency("$/jobs/" next_job,source))return 1
 }
 return 0
}
function row(verdict, job, reason) {
 print verdict,job_name(job),enc(reason)
 findings++
}
function bind_source(asset, consumer, step, producer, key) {
 if(!identity(asset) || dynamic_upload) {
  row("blocked",consumer,"the artifact cannot be bound to one same-run literal upload");return ""
 }
 if(uploads[asset]!=1) {
  row("fail",consumer,"the workflow must select exactly one same-run upload for " asset);return ""
 }
 step=upload[asset];producer=job_of(step)
 if(!good_action(tolower(value[step "/uses"])) || type[step "/with/path"]!="string" || value[step "/with/path"]=="") {
  row("blocked",producer,"the selected artifact " asset " has no supported upload source");return ""
 }
 if((step "/with/overwrite" in shape) && (type[step "/with/overwrite"]!="boolean" || value[step "/with/overwrite"]!="false")) {
  row("fail",producer,"the selected upload can overwrite the source of " asset);return ""
 }
 if(!needs_success(producer) || !needs_success(step)) {
  row("fail",producer,"the selected upload or producer cannot supply " asset " under a successful release dependency");return ""
 }
 for(key in walk)delete walk[key]
 if(!dependency(consumer,job_name(producer))) {
  row("fail",consumer,"the consumer of " asset " must successfully run after the upload job it depends on");return ""
 }
 return step
}
function supported_download(step, path) {
 if(!good_action(tolower(value[step "/uses"])))return 0
 for(path in shape)if(index(path,step "/with/")==1) {
  if(path!=step "/with/name" && path!=step "/with/path")return 0
 }
 return type[step "/with/name"]=="string" && identity(value[step "/with/name"])
}
function trace(step, asset, producer,i,child,input,upstream) {
 if(active[step]++) {row("blocked",job_of(step),"artifact input placement contains a cycle");return}
 if(seen[step]++) {active[step]--;return}
 producer=job_of(step)
 if(mac[job_name(producer)])
  row("mac",producer,"the selected release artifact " asset " is produced on a macOS runner")
 else if(!linux[job_name(producer)] || unknown[job_name(producer)])
  row("blocked",producer,"the runner for the selected release artifact " asset " is not resolved to Ubuntu")
 else row("pass",producer,"the selected release artifact " asset " is produced on Ubuntu")
 for(i=1;i<=download_count[producer];i++) {
  child=downloads[producer,i]
  if(step_number(child)>=step_number(step) || static_false(child))continue
  if(!supported_download(child)) {
   row("blocked",producer,"the source job has an unresolved or non-same-run artifact download");continue
  }
  input=value[child "/with/name"]
  upstream=bind_source(input,producer)
  if(upstream!="")trace(upstream,input)
 }
 active[step]--
}
function step_number(step) {sub(/^.*\//,"",step);return step+0}
FILENAME==ARGV[1] {
 if($1=="linux")linux[$2]=1
 else if($1=="mac")mac[$2]=1
 else if($1=="unknown")unknown[$2]=1
 next
}
$1~/^(map|list|scalar)$/ {shape[$2]=$1;type[$2]=$3;value[$2]=decode($4)}
$1=="scalar" && $3=="string" {
 step=$2;sub(/\/uses$/,"",step)
 ref=tolower($4)
 if($2~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/uses$/ &&
    (ref~/^mavergreen\/shipyard\/[.]github\/workflows\/publish-release[.]ya?ml@v1([.][0-9]+[.][0-9]+)?$/ ||
     $4~/^[.]\/[.]github\/workflows\/publish-release[.]ya?ml$/))publishers[++publisher_count]=step
 if($2!~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/steps\/[0-9]+\/uses$/)next
 if(ref~/^actions\/upload-artifact@/)upload_steps[++upload_count]=step
 else if(ref~/^actions\/download-artifact@/) {
  job=job_of(step)
  downloads[job,++download_count[job]]=step
 }
}
END {
 if(failed)exit 2
 for(i=1;i<=upload_count;i++) {
  step=upload_steps[i];name=value[step "/with/name"]
  if(name=="" && !((step "/with/name") in shape))name="artifact"
  if(!identity(name) || ((step "/with/name") in shape && type[step "/with/name"]!="string"))dynamic_upload=1
  else {uploads[name]++;upload[name]=step}
 }
 for(i=1;i<=publisher_count;i++) {
  publisher=publishers[i]
  if(value[publisher "/uses"]~/^[.]\// && value[publisher "/uses"]!=ENVIRON["SHIPYARD_TRUSTED_LOCAL_PUBLISHER"]) {
   row("blocked",publisher,"the local publication workflow cannot be bound to the shared publisher");continue
  }
  asset=value[publisher "/with/artifact"]
  if(type[publisher "/with/artifact"]!="string") {
   row("blocked",publisher,"the shared publisher needs an explicit same-run artifact name");continue
  }
  step=bind_source(asset,publisher)
  if(step!="")trace(step,asset)
 }
 if(!findings)row("blocked","-","no source-bound shared publisher selects a release artifact")
}
