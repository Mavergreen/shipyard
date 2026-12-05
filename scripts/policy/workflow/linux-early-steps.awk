# platform: host-agnostic
# spec: tests/policy-linux-early-test.sh -- recognize complete required calls to the installed shared preflight operations.
BEGIN {caller=ENVIRON["SHIPYARD_EARLY_CALLER"]}
function compact(text) {gsub(/[ \t\r\n]/,"",text);return text}
function required(path, cond,soft) {
 cond=path "/if";soft=path "/continue-on-error"
 return (!(cond in kind) || compact(value[cond])~/^(success\(\)|[$][{][{]success\(\)[}][}])$/) &&
        (!(soft in kind) || (type[soft]=="boolean" && value[soft]=="false"))
}
function current_checkout(step, name) {
 if(!required(step) ||
    ((step "/with/path") in kind && value[step "/with/path"]!=".") ||
    ((step "/with/ref") in kind && compact(value[step "/with/ref"])!="${{github.sha}}") ||
    ((step "/with/repository") in kind && compact(value[step "/with/repository"])!="${{github.repository}}"))return 0
 for(name in kind)if(index(name,step "/with/")==1 && name!~/\/(repository|ref|path|fetch-depth|fetch-tags|persist-credentials|token|submodules|lfs)$/)return 0
 return 1
}
function direct_program(text, parts,n,i,line,program) {
 gsub(/\\[ \t]*\n[ \t]*/," ",text);n=split(text,parts,"\n")
 for(i=1;i<=n;i++) {
  line=parts[i];sub(/^[ \t]+/,"",line);sub(/[ \t]+$/,"",line)
  if(line=="" || substr(line,1,1)=="#" || (program=="" && line~/^set -e(u)?$/))continue
  if(program!="")return ""
  program=line
 }
 return program
}
function split_arguments(text, i,c,next_char,quote,literal,started,current,n) {
 for(i in words)delete words[i];for(i in quoted_literal)delete quoted_literal[i]
 for(i=1;i<=length(text);i++) {
  c=substr(text,i,1);next_char=substr(text,i+1,1)
  if(c=="\\" || c=="`" || (c=="$" && next_char=="("))return 0
  if(quote!="") {
   if(c==quote)quote="";else current=current c
  } else if(c=="\"" || c=="'") {quote=c;started=1;if(c=="'")literal=1}
  else if(c=="#" && !started)break
  else if(c~/[;|&<>]/)return 0
  else if(c~/[ \t]/) {
   if(started) {words[++n]=current;quoted_literal[n]=literal;current="";literal=started=0}
  } else {current=current c;started=1}
 }
 if(quote!="")return 0
 if(started) {words[++n]=current;quoted_literal[n]=literal}
 return n
}
function program_args(step, program,n) {
 if(!required(step) || ((step "/working-directory") in kind && value[step "/working-directory"]!=".") ||
    ((step "/shell") in kind && value[step "/shell"]!~/^(sh|bash)$/))return 0
 program=direct_program(value[step "/run"]);n=split_arguments(program)
 if(!n || words[1]!~/^(sh|\/bin\/sh)$/ || quoted_literal[2])return 0
 return n
}
function collect_version(step, i,n,parts,line,variable,output,outputs) {
 if(value[step "/id"]!~/^[A-Za-z_][A-Za-z0-9_-]*$/ || !required(step) ||
    ((step "/working-directory") in kind && value[step "/working-directory"]!=".") ||
    ((step "/shell") in kind && value[step "/shell"]!~/^(sh|bash)$/))return
 n=split(value[step "/run"],parts,"\n")
 for(i=1;i<=n;i++) {
  line=parts[i];sub(/^[ \t]+/,"",line);sub(/[ \t]+$/,"",line)
  if(line=="" || substr(line,1,1)=="#" || line~/^set -e(u)?$/)continue
  if(variable=="" && line~/^[A-Za-z_][A-Za-z0-9_]*="?[$][(]sh "[$]SHIPYARD_SCRIPTS\/release-version[.]sh" --product [A-Za-z0-9_-]+[)]"?$/) {
   variable=substr(line,1,index(line,"=")-1);continue
  }
  if(variable!="" && line~/^printf '[A-Za-z_][A-Za-z0-9_-]*=%s\\n' /) {
   output=substr(line,9,index(line,"=")-9)
   if(line=="printf '" output "=%s\\n' \"$" variable "\" >> \"$GITHUB_OUTPUT\"") {outputs[output]=1;continue}
  }
  if(variable!="" && line~/^echo "[A-Za-z_][A-Za-z0-9_-]*=/) {
   output=substr(line,7,index(line,"=")-7)
   if(line=="echo \"" output "=$" variable "\" >> \"$GITHUB_OUTPUT\"") {outputs[output]=1;continue}
  }
  return
 }
 for(output in outputs)version_output[value[step "/id"],output]=1
}
function version_reference(step,text, parts,n) {
 if(text~/^[$][A-Za-z_][A-Za-z0-9_]*$/)text=value[step "/env/" substr(text,2)]
 text=compact(text)
 if(text!~/^v?[$][{][{]steps[.][A-Za-z_][A-Za-z0-9_-]*[.]outputs[.][A-Za-z_][A-Za-z0-9_-]*[}][}]$/)return ""
 sub(/^v?[$][{][{]steps[.]/,"",text);sub(/[}][}]$/,"",text)
 n=split(text,parts,".")
 if(n!=3 || parts[2]!="outputs" || !version_output[parts[1],parts[3]])return ""
 return parts[1] "/" parts[3]
}
function required_notes(step,n, i,tag,version,out,tags,versions,outs) {
 if(words[2]!~/^[$](SHIPYARD_SCRIPTS|[{]SHIPYARD_SCRIPTS[}])\/release-notes[.]sh$/)return 0
 for(i=3;i<n;i++) {
  if(words[i]=="--tag") {tag=(quoted_literal[i+1]?"":version_reference(step,words[i+1]));tags++}
  if(words[i]=="--version") {version=(quoted_literal[i+1]?"":version_reference(step,words[i+1]));versions++}
  if(words[i]=="--out") {out=words[i+1];outs++}
 }
 return tags==1 && versions==1 && outs==1 && tag!="" && tag==version && out!="" && out!~/^--/
}
function required_pins(n) {
 if(words[2]!~/^[$](SHIPYARD_SCRIPTS|[{]SHIPYARD_SCRIPTS[}])\/check-ingredient-pins[.]sh$/)return 0
 return (n==2 && caller==".github/workflows/repackage-on-ingredient-bump.yml") || (n==3 && words[3]==caller)
}
function inspect_job(job, path,root_ready,installed,i,step,ndecl,command,item) {
 path="$/jobs/" job
 if(("$/defaults/run" in kind) || ((path "/defaults/run") in kind) ||
    ("$/env/SHIPYARD_SCRIPTS" in kind) || ((path "/env/SHIPYARD_SCRIPTS") in kind) ||
    ("$/env/MAVERICKS_ROOT" in kind) || ((path "/env/MAVERICKS_ROOT") in kind))return
 for(item in version_output)delete version_output[item]
 for(i=0;((path "/steps/" i) in kind);i++) {
  step=path "/steps/" i;command=value[step "/uses"]
  if(command~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ && (value[step "/with/path"]=="" || value[step "/with/path"]==".")) {
   root_ready=current_checkout(step);installed=0
   for(item in version_output)delete version_output[item]
  }
  if(root_ready && tolower(command)~/^mavergreen\/shipyard\/[.]github\/actions\/install@v1([.][0-9]+[.][0-9]+)?$/ && required(step))installed=1
  if(!installed || ((step "/env/SHIPYARD_SCRIPTS") in kind) || ((step "/env/MAVERICKS_ROOT") in kind))continue
  if(contract=="notes-early")collect_version(step)
  ndecl=program_args(step)
  if(ndecl && (contract=="notes-early"?required_notes(step,ndecl):required_pins(ndecl))) {print "early\t" job;return}
 }
}
$1~/^(map|list|scalar)$/ {
 path=decode($2);kind[path]=$1;type[path]=$3;value[path]=decode($4)
 if(path~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*$/ && $1=="map")jobs[++count]=substr(path,8)
}
END {
 for(i=1;i<=count;i++) {
  if(contract=="version-linux-gate")inspect_version_job(jobs[i])
  else inspect_job(jobs[i])
 }
}
