# platform: host-agnostic
# spec: tests/policy-registry-member-test.sh -- package source scope comes from actual run, local use and upload path fields.
BEGIN{FS="\t"}
function setting(step,job,name, path) {
 path=step "/" name
 if(path in kind)return value[path]
 path=job "/defaults/run/" name
 if(path in kind)return value[path]
 return value["$/defaults/run/" name]
}
$1~/^(map|list|scalar)$/ {
 kind[$2]=$1;value[$2]=$4
 if($1!="scalar" || $3!="string")next
 if($2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/(uses|run)$/ ||
    $2~/^[$]\/jobs\/[^\/]+\/uses$/ ||
    $2~/^[$]\/runs\/steps\/[0-9]+\/(uses|run)$/)
  fields[++n]=$2
}
END {
 for(i=1;i<=n;i++) {
  key=fields[i];item=value[key];step=key;sub(/\/[^\/]+$/,"",step)
  if(key~/\/uses$/) {
   if(item~/^[.]\/[.]github\/workflows\/[^\/]+[.]ya?ml$/)
    print "dependency\t" substr(item,3)
   else if(item~/^[.]\/[A-Za-z0-9_.\/-]+$/ && substr(item,3)!~/(^|\/)\.\.?($|\/)|\/\//)
    print "action\t" substr(item,3)
   else if(tolower(item)~/^actions\/upload-artifact@/ && value[step "/with/path"]~/[.]pkg($|%0A)/)
    print "package\tartifact-upload"
   continue
  }
  job=step;sub(/\/steps\/[0-9]+$/,"",job)
  shell=setting(step,job,"shell");cwd=setting(step,job,"working-directory")
  if(shell!="" && shell!~/^(bash|sh|dash|ksh|zsh)([ \t]|$)/)continue
  if(cwd=="" || cwd=="." || cwd~/^[$][{][{][ \t]*github[.]workspace[ \t]*[}][}]$/)cwd="."
  if(cwd!~/^[A-Za-z0-9_.\/-]+$/ || cwd~/^\/|(^|\/)\.\.($|\/)/)cwd="@unknown"
  print "run\t" cwd "\t" item
 }
}
