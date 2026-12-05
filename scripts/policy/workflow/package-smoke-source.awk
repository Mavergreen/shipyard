# platform: host-agnostic
# spec: tests/policy-modern-smoke-source-test.sh -- bind the current-run artifact to one required smoke path.
BEGIN {FS=OFS="\t";smoke="$/jobs/" job_name}
function ordinary(node, condition) {
 condition=value[node "/if"];gsub(/[[:space:]]/,"",condition)
 return (value[node "/continue-on-error"]=="" || value[node "/continue-on-error"]=="false") &&
        (condition=="" || condition=="success()" || condition=="${{success()}}")
}
function root_path(p) {
 return p~/^[A-Za-z0-9_][A-Za-z0-9_.\/-]*$/ && p!~/(^|\/)\.\.?($|\/)|\/\// && p!~/\/$/
}
function check_source(step) {
 return ordinary(step) && value[step "/with/repository"]=="" &&
        value[step "/with/ref"]=="" && value[step "/with/path"]==""
}
$1=="scalar" {
 value[$2]=$4
 if($2~/^[$]\/jobs\/[^\/]+\/needs(\/[0-9]+)?$/) {
  split($2,parts,"/");needs[parts[3],$4]=1
 }
}
$1=="map" && $2~/^[$]\/jobs\/[^\/]+$/ {
 split($2,parts,"/");jobs[parts[3]]=1
}
$1=="map" && $2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+$/ {
 split($2,parts,"/");steps[parts[3],++count[parts[3]]]=$2
}
END {
 if((guest && value[smoke "/runs-on"]!~/^ubuntu-[a-zA-Z0-9_.-]+$/) ||
    (!guest && value[smoke "/runs-on"]!~/^macos-[a-zA-Z0-9_.-]+$/) ||
    (value[smoke "/continue-on-error"]!="" && value[smoke "/continue-on-error"]!="false"))exit 1
 for(job in jobs) {
  use=tolower(value["$/jobs/" job "/uses"])
  if(use~/^(mavergreen\/shipyard|[.])\/[.]github\/workflows\/publish-release[.]ya?ml(@|$)/) {
   publishers++
   if(!needs[job,job_name])exit 1
  }
 }
 if(!publishers)exit 1
 for(i=1;i<=count[job_name];i++) {
  step=steps[job_name,i]; use=tolower(value[step "/uses"])
  if(use~/^actions\/checkout@v[0-9]+$/ && check_source(step)) {checkout++;checkout_at=i}
  if(use~/^actions\/download-artifact@v[0-9]+$/) {
   name=value[step "/with/name"];where=value[step "/with/path"];download_at=i
   if(!ordinary(step) || name!~/^[A-Za-z0-9_.-]+$/ || !root_path(where) ||
      value[step "/with/run-id"]!="" || value[step "/with/repository"]!="" ||
      value[step "/with/github-token"]!="" || value[step "/with/pattern"]!="")exit 1
   downloads++
  }
  if(guest && use~/^mavergreen\/mavericks-vm@v1([.][0-9]+[.][0-9]+)?$/) {
   if(value[step "/with/run"]=="")exit 1
   runs++;run_at=i;run_step=step;body=value[step "/with/run"]
  } else if(value[step "/run"]!="") {
   if(guest)exit 1
   runs++;run_at=i;run_step=step;body=value[step "/run"]
  }
 }
 if(checkout!=1 || downloads!=1 || runs!=1 || checkout_at>run_at || download_at>run_at ||
    !ordinary(run_step))exit 1
 for(job in jobs)if(needs[job_name,job])for(i=1;i<=count[job];i++) {
  step=steps[job,i]; use=tolower(value[step "/uses"])
  if(use!~/^actions\/upload-artifact@v[0-9]+$/ || value[step "/with/name"]!=name)continue
  if(!ordinary(step))exit 1
  n=split(value[step "/with/path"],files,/%0A/)
  for(f=1;f<=n;f++) {
   if(files[f]~/^!/)exit 1
   if(files[f]==where "/*.pkg" || files[f]==where || files[f]==where "/")package_outputs++
  }
  producers++
 }
 if(producers!=1 || package_outputs!=1)exit 1
 for(key in value)if(index(key,run_step "/env/")==1) {
  ref=value[key];gsub(/[[:space:]]/,"",ref)
  if(ref!~/^[$][{][{]needs[.][A-Za-z0-9_-]+[.]outputs[.]version[}][}]$/)continue
  split(ref,parts,".");if(!needs[job_name,parts[2]] || value["$/jobs/" parts[2] "/outputs/version"]=="")exit 1
  version_var=substr(key,length(run_step "/env/")+1)
  versions++
 }
 if(versions!=1 || version_var!~/^[A-Za-z_][A-Za-z0-9_]*$/)exit 1
 if(guest && value[run_step "/with/envs"]!=version_var)exit 1
 for(i=1;i<=3;i++) {
  where_shell=(i==1?run_step:i==2?smoke "/defaults/run":"$/defaults/run")
  if(value[where_shell "/shell"]!="") {
   if(value[where_shell "/shell"]!~/^(sh|bash)$/)exit 1
   break
  }
 }
 if(value[run_step "/working-directory"]!="" || value[smoke "/defaults/run/working-directory"]!="" ||
    value["$/defaults/run/working-directory"]!="")exit 1
 print name,where,version_var,body
}
