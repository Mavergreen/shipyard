# platform: host-agnostic
# spec: tests/policy-launcher-only-test.sh -- select literal shell bodies unless the runner is positively non-Apple.
BEGIN{FS="\t"}
function known_nonapple(job, key,n,i,label,base) {
 key=job "/runs-on"
 if(kind[key]=="scalar" && typ[key]=="string")
  return value[key]~/^(ubuntu|windows)-(latest|slim|[0-9][A-Za-z0-9.-]*)$/
 if(kind[key]!="list")return 0
 for(i=0;(key "/" i) in value;i++) {
  base=key "/" i;label=tolower(value[base])
  if(kind[base]!="scalar" || typ[base]!="string" || label!~/^[A-Za-z0-9_.-]+$/ || label~/^(macos|darwin)(-|$)/)return 0
  if(label=="linux" || label=="windows")n++
 }
 return n==1
}
# spec: tests/check-family-conventions-3-test.sh -- preserve the legacy runner exemption during reader migration.
function legacy_nonapple(job, key,i,label) {
 key=job "/runs-on"
 if(kind[key]=="list") {
  for(i=0;(key "/" i) in value;i++)
   if(typ[key "/" i]!="string" || value[key "/" i]~/\$\{\{/ ||
      tolower(value[key "/" i])~/macos/)return 0
  return i>0
 }
 label=value[key]
 return typ[key]=="string" && label!~/\$\{\{/ && tolower(label)!~/macos/
}
function run_shell(step,job, field) {
 field=step "/shell"
 if(field in kind)return value[field]
 field=job "/defaults/run/shell"
 if(field in kind)return value[field]
 return value["$/defaults/run/shell"]
}
$1~/^(map|list|scalar)$/ {
 kind[$2]=$1;typ[$2]=$3;value[$2]=$4
 if($1=="scalar" && $3=="string" && ($2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/run$/ || (include_composite && $2~/^[$]\/runs\/steps\/[0-9]+\/run$/)))script[++n]=$2
}
END {
 for(i=1;i<=n;i++) {
  step=script[i];sub(/\/run$/,"",step)
  job=step;sub(/\/steps\/[0-9]+$/,"",job)
  if(job=="$/runs" && value["$/runs/using"]!="composite")continue
  if(legacy) {
   if(!legacy_nonapple(job))print value[script[i]]
   continue
  }
  if(!all_runners && known_nonapple(job))continue
  shell=run_shell(step,job)
  if(shell~/^(python|pwsh|powershell|cmd)([[:space:]]|$)/)continue
  # spec: tests/check-family-conventions-2-test.sh -- share the selected run identities with the ordinary notes checker.
  if(emit_step_paths) {print step;continue}
  if(shell=="" || shell~/^(bash|sh|dash|ksh|zsh)([[:space:]]|$)/)
   print "shell\t" value[script[i]]
  else
   print "unknown\t" value[script[i]]
 }
}
