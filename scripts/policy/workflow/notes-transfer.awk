# platform: host-agnostic
# spec: tests/policy-notes-transfer-test.sh -- link a direct generator, one exact producer upload and the same-run reusable publisher call.
BEGIN { FS="\t"; OFS="\t" }
function reject(status, reason) { print reason > "/dev/stderr"; exit status }
function literal_path(path) {
 return path ~ /^[A-Za-z0-9_][A-Za-z0-9_.\/-]*$/ && path !~ /(^|\/)\.\.?($|\/)|\/\//
}
function notes_name(path) { return path ~ /^[A-Za-z0-9_][A-Za-z0-9_.-]*[.]md$/ }
function successful(path, condition) {
 condition=value[path "/if"]
 gsub(/[ \t]/,"",condition)
 return (!(path "/if" in kind) || condition ~ /^(success\(\)|\$\{\{success\(\)\}\})$/) &&
        (!(path "/continue-on-error" in kind) || value[path "/continue-on-error"]=="false")
}
function publishing_condition(path, condition) {
 condition=value[path "/if"]
 if(path "/continue-on-error" in kind && value[path "/continue-on-error"]!="false")return ""
 if(condition~/^[ \t]*\$\{\{/) {
  if(condition!~/\}\}[ \t]*$/)return ""
  sub(/^[ \t]*\$\{\{[ \t]*/,"",condition);sub(/[ \t]*\}\}[ \t]*$/,"",condition)
 }
 if(condition !~ /^[ \t]*needs\.[-A-Za-z0-9_]+\.outputs\.[-A-Za-z0-9_]+[ \t]*==[ \t]*'(yes|no|true|false)'[ \t]*$/)return ""
 gsub(/[ \t]/,"",condition)
 return condition
}
function protected_generator(step,publisher,publish) {
 publish=publishing_condition(publisher)
 return successful(step) || (publish!="" && publish==publishing_condition(step))
}
function transfer_path(path, relative) {
 relative=path
 sub(/^[$]RUNNER_TEMP\//,"",relative)
 return literal_path(relative)
}
function job_of(step) { sub(/\/steps\/[0-9]+$/,"",step);return step }
function step_number(step) { sub(/^.*\//,"",step);return step+0 }
function same_root(path) {
 return (!(path "/working-directory" in kind) || value[path "/working-directory"]==".") &&
        (!(path "/shell" in kind) || value[path "/shell"]~/^(bash|sh)$/) &&
        (!(job_of(path) "/defaults/run/shell" in kind) || value[job_of(path) "/defaults/run/shell"]~/^(bash|sh)$/) &&
        (!("$/defaults/run/shell" in kind) || value["$/defaults/run/shell"]~/^(bash|sh)$/) &&
        (!(job_of(path) "/defaults/run/working-directory" in kind) ||
         value[job_of(path) "/defaults/run/working-directory"]==".") &&
        (!("$/defaults/run/working-directory" in kind) || value["$/defaults/run/working-directory"]==".")
}
FILENAME==ARGV[1] {
 if($1=="generator"){ generator_step[++generator_count]=$2; generator_out[generator_count]=$3 }
 if($1=="unbound-generator")unbound[$2]=1
 next
}
$1~/^(map|list|scalar)$/ {kind[$2]=$1}
$1=="scalar" {
 value[$2]=$4;type[$2]=$3
 if($2~/^[$]\/jobs\/[^\/]+\/uses$/ && $4~/(^|\/)publish-release[.]ya?ml(@[^\/]+)?$/) {
  publisher=$2;sub(/\/uses$/,"",publisher);publisher_count++
 } else if($2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ && tolower($4)~/^actions\/upload-artifact@/) {
  upload=$2;sub(/\/uses$/,"",upload);uploads[++upload_count]=upload
 }
}
END {
 if(publisher_count!=1)reject(2,"expected one identifiable shared publisher call")
 artifact=value[publisher "/with/artifact"]
 if(type[publisher "/with/artifact"]!="string" || artifact!~/^[A-Za-z0-9_][A-Za-z0-9_.-]*$/)
  reject(2,"the publish artifact name is not a supported literal")
 for(i=1;i<=upload_count;i++){
  upload=uploads[i]
  name=value[upload "/with/name"]
  if(index(name,"$"))reject(2,"an upload name could obscure the selected artifact identity")
  if(type[upload "/with/name"]=="string" && name==artifact){selected=upload;match_count++}
 }
 if(match_count!=1)reject(1,"the publisher must name one selected upload")
 producer=job_of(selected);job=producer;sub(/^.*\//,"",job)
 if(value[publisher "/needs"]==job) needed=1
 for(i=0;(publisher "/needs/" i) in kind;i++)if(value[publisher "/needs/" i]==job)needed=1
 if(!needed)
  reject(1,"the publisher must have the upload job as a successful dependency")
 if(!successful(publisher) && publishing_condition(publisher)=="")
  reject(2,"the publisher success condition is unresolved")
 if(!successful(selected) || (producer "/continue-on-error" in kind && value[producer "/continue-on-error"]!="false") ||
    (selected "/with/overwrite" in kind && value[selected "/with/overwrite"]!="false"))
  reject(1,"the selected upload and its producer must succeed without replacement")
 if(tolower(value[selected "/uses"])!~/^actions\/upload-artifact@v[4-9]([.][0-9]+)*$/ ||
    (selected "/with/archive" in kind && value[selected "/with/archive"]!="true") ||
    (producer "/strategy/matrix" in kind))
  reject(2,"unsupported upload action or matrix producer shape")
 upload_path=value[selected "/with/path"]
 if(upload_path~/^[$]\{\{[ \t]*runner[.]temp[ \t]*\}\}\//) {
  temporary_upload=1
  sub(/^[$]\{\{[ \t]*runner[.]temp[ \t]*\}\}/,"$RUNNER_TEMP",upload_path)
  sub(/\/[*]$/,"",upload_path)
  if("$/env/RUNNER_TEMP" in kind || producer "/env/RUNNER_TEMP" in kind)
   reject(2,"runner temporary path is shadowed in workflow or job environment")
 }
 sub(/^\.\//,"",upload_path);sub(/\/$/,"",upload_path)
 if(!(temporary_upload ? transfer_path(upload_path) : literal_path(upload_path)))
  reject(2,"unsupported nonliteral upload path or path list")
 for(step in unbound)
  if(job_of(step)==producer && step_number(step)<step_number(selected))
   reject(2,"unbound shell flow in a candidate notes generator step")
 for(i=1;i<=generator_count;i++){
  step=generator_step[i]
  if(job_of(step)!=producer || step_number(step)>=step_number(selected))continue
  if(!successful(step) && publishing_condition(step)=="")
   reject(2,"the same-job generator success condition is unresolved")
  if(!protected_generator(step,publisher) || !same_root(step))reject(1,"the same-job generator must run when its publisher is selected")
  generated=generator_out[i];sub(/^\.\//,"",generated)
  if(generated~/^[$]RUNNER_TEMP\// && ("$/env/RUNNER_TEMP" in kind ||
     producer "/env/RUNNER_TEMP" in kind || step "/env/RUNNER_TEMP" in kind))
   reject(2,"runner temporary path is shadowed in the generator environment")
  witness=step;generator_witnesses++
 }
 if(generator_witnesses!=1 || !transfer_path(generated))
  reject(1,"the upload needs exactly one earlier direct notes generator in its job")
 if(upload_path==generated){relative=generated;sub(/^.*\//,"",relative)}
 else if(index(generated,upload_path "/")==1)relative=substr(generated,length(upload_path)+2)
 else reject(1,"the selected upload does not contain the generated notes path")
 if(!notes_name(relative))reject(2,"unsupported nested or nonliteral published notes path")
 notes=value[publisher "/with/notes-file"]
 if(!(publisher "/with/notes-file" in kind))notes="-"
 else if(type[publisher "/with/notes-file"]!="string" || !notes_name(notes))reject(2,"unsupported nonliteral notes-file input")
 print witness,generated,selected,artifact,publisher,relative,notes,value[publisher "/uses"]
}
