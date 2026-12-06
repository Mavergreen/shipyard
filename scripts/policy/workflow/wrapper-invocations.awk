# platform: host-agnostic
# spec: tests/policy-version-wrapper-tracked-test.sh -- read executable shell steps at the root checkout.
BEGIN{FS="\t"}
function version_disabled(path, condition) {
 condition=value[path "/if"]
 return condition~/^[ 	]*(false|[$][{][{][ 	]*false[ 	]*[}][}])[ 	]*$/
}
function effective(path,job,field, key) {
 key=path "/" field
 if(key in kind)return value[key]
 key=job "/defaults/run/" field
 if(key in kind)return value[key]
 return value["$/defaults/run/" field]
}
$1~/^(map|list|scalar)$/ {
 kind[$2]=$1;value[$2]=$4
 if($1=="scalar" && $3=="string" && $2~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*\/steps\/[0-9]+\/run$/)runs[++n]=$2
}
END {
 for(i=1;i<=n;i++) {
  path=runs[i];sub(/\/run$/,"",path)
  job=path;sub(/\/steps\/[0-9]+$/,"",job)
  if((version_source || ordinary) && (version_disabled(path) || version_disabled(job)))continue
  cwd=effective(path,job,"working-directory")
  shell=effective(path,job,"shell")
  if(shell~/^(python|pwsh|powershell|cmd)([[:space:]]|$)/)continue
  if(history) {
   if(ordinary && shell!="" && shell!~/^(bash|sh)$/)continue
   if(cwd=="" || cwd==".")cwd="."
   if(shell!="" && shell!~/^(bash|sh|dash|ksh|zsh)([[:space:]]|$)/)cwd="@unknown"
   print path "\t" cwd "\t" value[runs[i]]
   continue
  }
  if(cwd~/^([.]\/?)?$/ || cwd~/^\$[{][{][ \t]*github[.]workspace[ \t]*[}][}]$/)location="root"
  else if(build_outputs && cwd~/^[A-Za-z0-9_.+-][A-Za-z0-9_.+\/ -]*$/)location=cwd
  else if(index(cwd,"${{"))location="unknown"
  else continue
  if(shell!="" && shell!~/^(bash|sh|dash|ksh|zsh)$/)location="unknown"
  if(build_outputs && location=="unknown")continue
  print location "\t" value[runs[i]]
 }
}
