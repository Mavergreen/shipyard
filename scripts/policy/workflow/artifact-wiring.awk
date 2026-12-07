# platform: host-agnostic
# spec: tests/policy-artifact-gate-wired-test.sh -- match a required final conformance stream to the exact collected and published directory.
BEGIN {FS="\t"}
# spec: tests/policy-artifact-gate-wired-test.sh -- a user function never receives a never-assigned element:
#       GNU awk 5.3 aborts reading it back once the function has modified its parameter.
function val(key) {return (key in value)?value[key]:""}
function compact(text) {gsub(/[ \t\r\n]/,"",text);return text}
function required(node, cond,foreground) {
 cond=compact(val(node "/if"))
 foreground=(!(node "/continue-on-error" in kind) ||
             (type[node "/continue-on-error"]=="boolean" && value[node "/continue-on-error"]=="false"))
 return foreground && (cond=="" || cond=="success()" || cond=="${{success()}}")
}
function publisher(node, target) {
 target=tolower(value[node "/uses"])
 return target~/^[.]\/[.]github\/workflows\/publish-release[.]ya?ml$/ ||
        target~/^mavergreen\/shipyard\/[.]github\/workflows\/publish-release[.]ya?ml@v1([.][0-9]+[.][0-9]+)?$/
}
function a_normal_publisher(node, cond) {
 cond=value[node "/if"]
 if(cond!="") {
  inspection=1;evaluate_expression(cond);inspection=0
  if(has_status && compact(cond)!~/^(success\(\)|[$][{][{]success\(\)[}][}])$/)return 0
 }
 return (!(node "/continue-on-error" in kind) ||
         (type[node "/continue-on-error"]=="boolean" && value[node "/continue-on-error"]=="false"))
}
function source_checkout(step, ref,repo,path) {
 ref=compact(val(step "/with/ref"));repo=compact(val(step "/with/repository"));path=value[step "/with/path"]
 return required(step) && (ref=="" || ref=="${{github.sha}}") &&
        (repo=="" || repo=="${{github.repository}}") && (path=="" || path==".")
}
function step_shell(step,job, option) {
 option=value[step "/shell"]
 if(option=="")option=value[job "/defaults/run/shell"]
 if(option=="")option=value["$/defaults/run/shell"]
 if(option!="" && option!~/^(sh|bash)$/)return 0
 if(option=="" && tolower(value[job "/runs-on"])~/^windows-/)return 0
 option=value[step "/working-directory"]
 if(option=="")option=value[job "/defaults/run/working-directory"]
 if(option=="")option=value["$/defaults/run/working-directory"]
 return option=="" || option=="."
}
function script_is(argument,name,self_scripts,installed) {
 return (self_scripts && (argument=="scripts/" name || argument=="\"scripts/" name "\"")) ||
        (installed && argument=="\"$SHIPYARD_SCRIPTS/" name "\"")
}
function unquote(argument) {
 if(argument~/^"[^"]*"$/)return substr(argument,2,length(argument)-2)
 if(index(argument,"\""))return ""
 return argument
}
function bound_path(argument) {
 if(argument~/^[$](DIST|[{]DIST[}])($|\/)/) {
  if(dist_root=="")return ""
  sub(/^[$](DIST|[{]DIST[}])/,dist_root,argument)
 }
 if(argument~/^[$][{][{][ \t]*env[.]DIST[ \t]*[}][}]($|\/)/) {
  if(dist_root=="")return ""
  sub(/^[$][{][{][ \t]*env[.]DIST[ \t]*[}][}]/,dist_root,argument)
 }
 sub(/^[$][{][{][ \t]*runner[.]temp[ \t]*[}][}]\//,"@temp/",argument)
 return argument
}
function directory(argument) {
 argument=unquote(argument)
 if(argument~/^@temp\//)return ""
 return clean_directory(bound_path(argument))
}
function clean_directory(argument) {
 sub(/^[.]\//,"",argument);sub(/\/$/,"",argument)
 if(argument!~/^(@temp\/)?[A-Za-z0-9_][A-Za-z0-9_.\/-]*$/ || argument~/(^|\/)\.\.?($|\/)|\/\//)return ""
 return argument
}
function runner_path(text) {
 if(!sub(/^[$](RUNNER_TEMP|[{]RUNNER_TEMP[}])\//,"@temp/",text))return ""
 return clean_directory(text)
}
function declared_dist(body,installed, lines,n,i,line,origin,var,eq,argument,value_text,block,output,complete) {
 if(index(body,"$GITHUB_ENV")==0)return "-"
 gsub(/;[ \t]+/,"\n",body)
 gsub(/[{][ \t]+echo /,"{\necho ",body)
 n=split(body,lines,"\n")
 for(i=1;i<=n;i++) {
  line=lines[i];sub(/^[ \t]+/,"",line);sub(/[ \t]+$/,"",line)
  if(line=="" || substr(line,1,1)=="#" || line~/^set -e(u)?$/)continue
  if(installed && line=="CL=\"$(sh \"$SHIPYARD_SCRIPTS/fetch_clang22.sh\" components/clang22)\"")continue
  if(line=="{" && !block && !complete) {block=1;continue}
  if(line=="} >> \"$GITHUB_ENV\"" && block && !complete) {block=0;complete=1;continue}
  if(!block && !complete && line~/^[A-Za-z_][A-Za-z0-9_]*="[$][^"]+"$/) {
   eq=index(line,"=");var=substr(line,1,eq-1);origin=runner_path(substr(line,eq+2,length(line)-eq-2))
   if(origin=="")return ""
   continue
  }
  if(!complete && line~/^echo "[A-Z_][A-Z0-9_]*=[^"]+"( >> "[$]GITHUB_ENV")?$/) {
   if(block && line~/ >> /)return ""
   if(!block && !sub(/ >> "[$]GITHUB_ENV"$/,"",line))return ""
   if(!block)complete=1
   if(line!~/^echo "DIST=/)continue
   argument=substr(line,12,length(line)-12)
   value_text=runner_path(argument)
   if(value_text=="" && var!="" && index(argument,"$" var "/")==1)
    value_text=clean_directory(origin substr(argument,length(var)+2))
   if(value_text=="" || output!="")return ""
   output=value_text;continue
  }
  return ""
 }
 return (!complete || block)?"":output==""?"-":output
}
function version_expression(text) {
 gsub(/[$][{][{][ \t]*(steps|needs)[.][A-Za-z_0-9-]+[.]outputs[.][A-Za-z_0-9-]+[ \t]*[}][}]/,"1.0.0",text)
 return text
}
function command_version(argument) {
 return unquote(argument)~/^([$][A-Za-z_][A-Za-z0-9_]*|v?[0-9][A-Za-z0-9.+-]*)$/
}
function known_read_only(text,checked,self_scripts,installed, words,n,path) {
 gsub(/\\[ \t]*\n[ \t]*/," ",text)
 sub(/^[ \t]+/,"",text);sub(/[ \t\n]+$/,"",text)
 if(text=="ls -l " checked)return 1
 if(text~/^(set -e(u)?\n)?tar -cf "[$]RUNNER_TEMP\/[A-Za-z0-9_.-]+[.]tar" -C "[$]MAVERICKS_BUILD_ROOT\/[A-Za-z0-9_.-]+" [A-Za-z0-9_.\/ -]+$/ &&
    checked!~/^@temp\//)return 1
 n=split(version_expression(text),words,/[ \t]+/)
 if(words[1]!~/^(sh|\/bin\/sh)$/)return 0
 if(n==2 && script_is(words[2],"assert-tree-clean.sh",self_scripts,installed))return 1
 if(n!=6 || !script_is(words[2],"assert_appcast_upgradeable.sh",self_scripts,installed) ||
    words[3]!="--appcast" || words[5]!="--version" || !command_version(words[6]))return 0
 path=directory(words[4])
 return path~/[.]xml$/ && index(path,checked "/")==1
}
function fact_source(text,self_scripts,installed, words,n) {
 n=split(version_expression(text),words,/[ \t]+/)
 if(n!=4 || words[1]!~/^(sh|\/bin\/sh)$/ ||
    !script_is(words[2],"artifact-facts.sh",self_scripts,installed) ||
    !command_version(words[4]))return ""
 return directory(words[3])
}
function inspect_gate(body,self_scripts,installed, lines,total,i,line,words,n,paths,selected,facts,var,eq,split_pipe) {
 gsub(/\\[ \t]*\n[ \t]*/," ",body);total=split(body,lines,"\n")
 for(i=1;i<=total;i++) {
  line=lines[i];sub(/^[ \t]+/,"",line);sub(/[ \t]+$/,"",line)
  if(line=="" || substr(line,1,1)=="#")continue
  if(selected!="") {
   if(!known_read_only(line,selected,self_scripts,installed))return ""
   continue
  }
  if(facts=="") {
   if(line~/^set -e(u)?$/ ||
      line~/^[A-Za-z_][A-Za-z0-9_]*=\047[$][{][{][ \t]*(steps|needs)[.][A-Za-z_0-9-]+[.]outputs[.][A-Za-z_0-9-]+[ \t]*[}][}]\047$/)
    continue
   if(line~/^[A-Za-z_][A-Za-z0-9_]*="[$][(].*[)]"$/) {
    eq=index(line,"=");var=substr(line,1,eq-1)
    facts=fact_source(substr(line,eq+4,length(line)-eq-5),self_scripts,installed)
    if(facts=="")return ""
    continue
   }
  }
  split_pipe=split(line,paths,/[ \t]+[|][ \t]+/)
  if(split_pipe!=2)return ""
  n=split(paths[2],words,/[ \t]+/)
  if(n!=2 || words[1]!~/^(sh|\/bin\/sh)$/ ||
     !script_is(words[2],"check-artifact-conformance.sh",self_scripts,installed))return ""
  if(facts=="")selected=fact_source(paths[1],self_scripts,installed)
  else if(paths[1]=="printf \047%s\\n\047 \"$" var "\"")selected=facts
  if(selected=="")return ""
 }
 return selected
}
function verified_paths(text,checked, choices,n,j,pattern) {
 n=split(text,choices,"\n")
 for(j=1;j<=n;j++) {
  pattern=choices[j];sub(/^[ \t]+/,"",pattern);sub(/[ \t]+$/,"",pattern)
  if(pattern=="")continue
  if(pattern~/^@temp\//)return 0
  pattern=bound_path(pattern)
  if(pattern=="")return 0
  sub(/^[.]\//,"",pattern);sub(/\/$/,"",pattern)
  if(pattern==checked)continue
  if(index(pattern,checked "/")!=1 ||
     substr(pattern,length(checked)+2)!~/^[A-Za-z0-9_.*+\/-]+$/ ||
     pattern~/(^|\/)\.\.?($|\/)|\/\//)return 0
 }
 return n>0 && text~/[^ \t\n]/
}
function writes_checked_directory(text,checked, words,n,destination) {
 sub(/^[ \t]+/,"",text);sub(/[ \t\n]+$/,"",text)
 n=split(text,words,/[ \t]+/)
 if(n!=3 || words[1]!~/^(cp|mv|install)$/)return 0
 destination=directory(words[3])
 return destination==checked || index(destination,checked "/")==1
}
function inspect_uploads(job, path,i,step,target,checked,installed,self_scripts,ready,gate,name,job_required,exported,unresolved_directory) {
 path="$/jobs/" job;dist_root=""
 job_required=(required(path) && !("$/env/SHIPYARD_SCRIPTS" in kind) &&
   !(path "/env/SHIPYARD_SCRIPTS" in kind) && !("$/env/MAVERICKS_ROOT" in kind) &&
   !(path "/env/MAVERICKS_ROOT" in kind))
 for(i=0;(path "/steps/" i) in kind;i++) {
  step=path "/steps/" i;target=tolower(value[step "/uses"])
  if(target~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ && value[step "/with/path"]~/^([.])?$/) {
   ready=source_checkout(step);checked="";unresolved_directory="";installed=0
   self_scripts=(ready && ENVIRON["SHIPYARD_ARTIFACT_SELF"]=="1")
   continue
  }
  if(target~/^mavergreen\/shipyard\/[.]github\/actions\/install@v1([.][0-9]+[.][0-9]+)?$/ && required(step) && ready) {
   installed=1;checked="";unresolved_directory=""
   continue
  }
  if(target~/^actions\/upload-artifact@v[0-9]+([.][0-9]+)*$/) {
   name=value[step "/with/name"]
   if(name~/^[A-Za-z0-9_.-]+$/) {
    upload_count[name]++
    if(job_required && required(step)) {
     if(checked!="" && verified_paths(val(step "/with/path"),checked))verified_upload[name]=job
     else if(unresolved_directory!="" && verified_paths(val(step "/with/path"),unresolved_directory))
      unresolved_upload[name]=job
    }
   }
   continue
  }
  if(!ready || !step_shell(step,path) ||
     step "/env/SHIPYARD_SCRIPTS" in kind || step "/env/MAVERICKS_ROOT" in kind || step "/env/DIST" in kind) {checked="";continue}
  if(checked!="" && known_read_only(val(step "/run"),checked,self_scripts,installed))continue
  if(checked!="") {
   unresolved_directory=(writes_checked_directory(val(step "/run"),checked)?"":checked)
  } else if(unresolved_directory!="" && writes_checked_directory(val(step "/run"),unresolved_directory))
   unresolved_directory=""
  exported=declared_dist(val(step "/run"),installed)
  if(exported!="-")dist_root=(required(step)?exported:"")
  gate=(required(step)?inspect_gate(val(step "/run"),self_scripts,installed):"")
  if(gate!="")unresolved_directory=""
  checked=gate
 }
}
function need_edge(target,source, i,dep) {
 if(walked[target]++)return 0
 for(i=1;i<=need_count[target];i++) {
  dep=need[target,i]
  if(dep==source)return 1
  if(required("$/jobs/" dep) && need_edge(dep,source))return 1
 }
 return 0
}
$1~/^(map|list|scalar)$/ {
 p=decode($2);kind[p]=$1;type[p]=$3;value[p]=decode($4)
 if(p~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*$/ && $1=="map")job_id[++job_count]=substr(p,8)
 if(p~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/needs(\/[0-9]+)?$/ && $1=="scalar" && $3=="string") {
  split(p,parts,"/");need[parts[3],++need_count[parts[3]]]=value[p]
 }
}
END {
 if(failed)exit 2
 for(index_job=1;index_job<=job_count;index_job++)inspect_uploads(job_id[index_job])
 for(index_job=1;index_job<=job_count;index_job++) {
  job=job_id[index_job];node="$/jobs/" job
  if(!publisher(node))continue
  targets++
  asset=value[node "/with/artifact"];source=verified_upload[asset]
  target=value[node "/uses"]
  if(target~/^[.]\// && target!=ENVIRON["SHIPYARD_ARTIFACT_LOCAL_PUBLISHER"])bad=1
  for(visit in walked)delete walked[visit]
  if(upload_count[asset]!=1 || !a_normal_publisher(node))bad=1
  else if(source!="" && need_edge(job,source))continue
  else if(source=="" && unresolved_upload[asset]!="" && need_edge(job,unresolved_upload[asset]))pending=1
  else bad=1
 }
 if(bad)print "fail"
 else if(pending)print "unresolved-mutation"
 else if(!targets)print "unresolved"
 else print "pass"
}
