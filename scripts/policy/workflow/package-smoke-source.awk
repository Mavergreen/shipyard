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
function inputs_match(step,allowed, key,prefix) {
 prefix=step "/with/"
 for(key in fields)if(index(key,prefix)==1 &&
    index(" " allowed " "," " substr(key,length(prefix)+1) " ")==0)return 0
 return 1
}
function normalized_run(step, body) {
 body=value[step "/run"]
 sub(/%0A$/,"",body)
 gsub(/ \\%0A[ \t]+/," ",body)
 gsub(/%0A[ \t]+/,"%0A",body)
 return body
}
function suite_producer(job,package_at,artifact, j,i,step,body,compiled_at,compile_count,uploaded_at,upload_count,wanted,paths) {
 if(artifact=="sdl3-smoke") {
  wanted="set -eu%0Ash tests/smoke/build.sh \"$PREFIX\" \"$RUNNER_TEMP/smoke/sdl3-mavericks-smoke\"" \
         "%0Atest -d \"$RUNNER_TEMP/smoke\" && test ! -L \"$RUNNER_TEMP/smoke\" || exit 1" \
         "%0Afor probe in \"$RUNNER_TEMP/smoke/sdl3-mavericks-smoke\" \"$RUNNER_TEMP/smoke/sdl2-mavericks-smoke\"; do" \
         "%0Atest -f \"$probe\" && test -x \"$probe\" && test ! -L \"$probe\" || exit 1%0Adone"
  paths="${{ runner.temp }}/smoke/sdl3-mavericks-smoke%0A${{ runner.temp }}/smoke/sdl2-mavericks-smoke"
 } else {
  wanted="set -eu%0Ash build/stage-cross-tests.sh \"$(dirname \"$APP\")\" \"$RUNNER_TEMP/prospero-cross-tests\"" \
         "%0Ash \"$SHIPYARD_SCRIPTS/policy/snapshot.sh\" --tree --root \"$RUNNER_TEMP/prospero-cross-tests\"" \
         " --out \"$RUNNER_TEMP/prospero-cross-tests.inputs.tsv\""
  paths="${{ runner.temp }}/prospero-cross-tests%0A${{ runner.temp }}/prospero-cross-tests.inputs.tsv"
 }
 for(j in jobs)for(i=1;i<=count[j];i++) {
  step=steps[j,i]
  if(j==job && ordinary(step) && value[step "/working-directory"]=="" &&
     value[step "/shell"]~/^(bash|sh)?$/ && value[step "/uses"]=="") {
   body=normalized_run(step)
   if(body==wanted){compiled_at=i;compile_count++}
  }
  if(tolower(value[step "/uses"])~/^actions\/upload-artifact@/ && value[step "/with/name"]==artifact) {
   body=value[step "/with/path"];sub(/%0A$/,"",body)
   if(j!=job || !ordinary(step) || tolower(value[step "/uses"])!="actions/upload-artifact@v7" ||
      !inputs_match(step,"name path if-no-files-found") || value[step "/with/if-no-files-found"]!="error" ||
      body!=paths)return 0
   uploaded_at=i;upload_count++
  }
 }
 return compile_count==1 && upload_count==1 && package_at<compiled_at && compiled_at+1==uploaded_at
}
function prospero_preparation(install,restore,companion,quote,restore_command,fetch_command) {
 quote=sprintf("%c",39)
 restore_command="set -eu%0Amkdir cross-tests%0Ash \"$SHIPYARD_SCRIPTS/policy/restore-executable-tree.sh\" cross-download/prospero-cross-tests" \
                 " cross-download/prospero-cross-tests.inputs.tsv cross-tests/prospero-cross-tests" \
                 " bin/prospero_test bin/prospero_fonttest bin/prospero-desktop-test bin/ariel_test bin/ariel_fuzzcheck"
 fetch_command="set -eu%0ASDLV=\"$(tr -d " quote "[:space:]" quote " < components/sdl3/version)\"" \
               "%0Ash \"$SHIPYARD_SCRIPTS/fetch-release-pkg.sh\" sdl3 \"$SDLV\" \"sdl3-$SDLV.pkg\" dist"
 return tolower(value[install "/uses"])=="mavergreen/shipyard/.github/actions/install@v1" &&
        ordinary(install) && !(install "/with" in fields) && !(install "/env" in fields) &&
        plain_host_run(restore) && normalized_run(restore)==restore_command &&
        plain_host_run(companion) && normalized_run(companion)==fetch_command
}
function plain_host_run(step) {
 return ordinary(step) && !(step "/env" in fields) && value[step "/uses"]=="" &&
        value[step "/working-directory"]=="" && value[step "/shell"]~/^(bash|sh)?$/
}
{fields[$2]=$1}
$1=="scalar" {
 value[$2]=$4;type[$2]=$3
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
   publishers++;publisher=job
   if(!needs[job,job_name])exit 1
  }
 }
 if(!publishers)exit 1
 prospero=guest && product=="prospero" && suite=="tests/on-target.sh"
 for(i=1;i<=count[job_name];i++) {
  step=steps[job_name,i]; use=tolower(value[step "/uses"])
  if(use~/^actions\/checkout@v[0-9]+$/ && check_source(step)) {checkout++;checkout_at=i;checkout_step=step}
  if(use~/^actions\/download-artifact@v[0-9]+$/) {
   name=value[step "/with/name"];where=value[step "/with/path"];download_at=i
   if(!ordinary(step) || name!~/^[A-Za-z0-9_.-]+$/ || !root_path(where) ||
      value[step "/with/run-id"]!="" || value[step "/with/repository"]!="" ||
      value[step "/with/github-token"]!="" || value[step "/with/pattern"]!="")exit 1
   download_step[++downloads]=step
  }
  if(guest && use~/^mavergreen\/mavericks-vm@v1([.][0-9]+[.][0-9]+)?$/) {
   if(value[step "/with/run"]=="")exit 1
   runs++;run_at=i;run_step=step;body=value[step "/with/run"]
  } else if(value[step "/run"]!="") {
   if(prospero){host_runs++;continue}
   if(guest)exit 1
   runs++;run_at=i;run_step=step;body=value[step "/run"]
  }
 }
 dual=downloads==2 && (prospero || (guest && product=="sdl3" && suite=="tests/on-target.sh"))
 probe_artifact=dual ? (prospero ? "prospero-cross-tests" : "sdl3-smoke") : "-"
 if(checkout!=1 || (downloads!=1 && !dual) || (!dual && host_runs) || runs!=1 || checkout_at>run_at || download_at>run_at ||
    !ordinary(run_step))exit 1
 if(dual) {
  package_download=download_step[1];probe_download=download_step[2]
  name=value[package_download "/with/name"];where=value[package_download "/with/path"]
  condition=value[smoke "/if"];q=sprintf("%c",39)
  fork_guard="github.event_name != " q "pull_request" q " || github.event.pull_request.head.repo.full_name == github.repository"
  expected_steps=prospero ? 7 : 4
  first_download=prospero ? 3 : 2
  if(count[job_name]!=expected_steps || checkout_at!=1 || run_at!=expected_steps ||
     package_download!=steps[job_name,first_download] || probe_download!=steps[job_name,first_download+1] ||
     tolower(value[checkout_step "/uses"])!="actions/checkout@v7" ||
     !inputs_match(checkout_step,"persist-credentials") ||
     type[checkout_step "/with/persist-credentials"]!="boolean" || value[checkout_step "/with/persist-credentials"]!="false" ||
     name!=product || where!="dist" || value[probe_download "/with/name"]!=probe_artifact ||
     value[probe_download "/with/path"]!=(prospero ? "cross-download" : "smoke") ||
     tolower(value[package_download "/uses"])!="actions/download-artifact@v8" ||
     tolower(value[probe_download "/uses"])!="actions/download-artifact@v8" ||
     !inputs_match(package_download,"name path") || !inputs_match(probe_download,"name path") ||
     !inputs_match(run_step,"envs image-key copyback aqua-session run") ||
     type[run_step "/with/aqua-session"]!="boolean" || value[run_step "/with/aqua-session"]!="true" ||
     type[run_step "/with/copyback"]!="boolean" || value[run_step "/with/copyback"]!="false" ||
     value[run_step "/with/image-key"]!="${{ secrets.MAVERICKS_VM_KEY }}" ||
     (condition!="" && condition!=fork_guard))exit 1
  if(prospero && (host_runs!=2 || ("$/env" in fields) || (smoke "/env" in fields) ||
     !prospero_preparation(steps[job_name,2],steps[job_name,5],steps[job_name,6])))exit 1
 }
 for(job in jobs)if(needs[job_name,job])for(i=1;i<=count[job];i++) {
  step=steps[job,i]; use=tolower(value[step "/uses"])
  if(use!~/^actions\/upload-artifact@v[0-9]+$/ || value[step "/with/name"]!=name)continue
  if(!ordinary(step))exit 1
  n=split(value[step "/with/path"],files,/%0A/)
  for(f=1;f<=n;f++) {
   if(files[f]~/^!/)exit 1
   if(files[f]==where "/*.pkg" || files[f]==where || files[f]==where "/")package_outputs++
  }
  producers++;package_job=job;package_at=i;package_upload=step
 }
 if(producers!=1 || package_outputs!=1)exit 1
 for(key in value)if(index(key,run_step "/env/")==1) {
  ref=value[key];gsub(/[[:space:]]/,"",ref)
  if(ref!~/^[$][{][{]needs[.][A-Za-z0-9_-]+[.]outputs[.]version[}][}]$/)continue
  split(ref,parts,".");if(!needs[job_name,parts[2]] || value["$/jobs/" parts[2] "/outputs/version"]=="")exit 1
  version_job=parts[2]
  version_var=substr(key,length(run_step "/env/")+1)
  versions++
 }
 if(versions!=1 || version_var!~/^[A-Za-z_][A-Za-z0-9_]*$/)exit 1
 if(guest && value[run_step "/with/envs"]!=version_var)exit 1
 if(dual) {
  publish_path="$/jobs/" publisher
  if(publishers!=1 || !needs[publisher,package_job] || !needs[publisher,version_job] ||
     value[publish_path "/with/product"]!=product || value[publish_path "/with/artifact"]!=name ||
     value[publish_path "/if"]!="needs." version_job ".outputs.publish == " q "yes" q ||
     !ordinary("$/jobs/" package_job) || value["$/jobs/" package_job "/defaults/run/working-directory"]!="" ||
     value["$/jobs/" package_job "/defaults/run/shell"]!~/^(bash|sh)?$/ ||
     tolower(value[package_upload "/uses"])!="actions/upload-artifact@v7" ||
     !inputs_match(package_upload,"name path if-no-files-found") ||
     value[package_upload "/with/if-no-files-found"]!="error" ||
     !suite_producer(package_job,package_at,probe_artifact))exit 1
  if(prospero && (version_var!="PROSPERO_FULL_VERSION" || !needs[package_job,version_job]))exit 1
 }
 for(i=1;i<=3;i++) {
  where_shell=(i==1?run_step:i==2?smoke "/defaults/run":"$/defaults/run")
  if(value[where_shell "/shell"]!="") {
   if(value[where_shell "/shell"]!~/^(sh|bash)$/)exit 1
   break
  }
 }
 if(value[run_step "/working-directory"]!="" || value[smoke "/defaults/run/working-directory"]!="" ||
    value["$/defaults/run/working-directory"]!="")exit 1
 print name,where,version_var,body,probe_artifact
}
