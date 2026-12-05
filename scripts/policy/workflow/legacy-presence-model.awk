# platform: host-agnostic
# spec: tests/policy-workflow-presence-test.sh -- use typed workflow operation fields rather than names or prose.
BEGIN {FS="\t"}
function pres_decode(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function pres_disabled(path) {
 return values[path "/if"]~/^[ \t]*(false|[$][{][{][ \t]*false[ \t]*[}][}])[ \t]*$/
}
$1=="scalar" {
 path=pres_decode($2);values[path]=pres_decode($4);raw[path]=$4
 if($3=="string" && path~/^[$]\/jobs\/[^\/]+\/(uses|steps\/[0-9]+\/(run|uses))$/)order[++n]=path
}
END {
 for(i=1;i<=n;i++) {
  path=order[i];job=path;sub(/\/(uses|steps\/.*)$/,"",job)
  position=path;sub(/\/(run|uses)$/,"",position)
  if(pres_disabled(job) || pres_disabled(position))continue
  if(path~/\/run$/) {print "shell\t" raw[path];continue}
  reference=tolower(values[path])
  if(path~/^[$]\/jobs\/[^\/]+\/uses$/ &&
     reference~/^([.]\/|mavergreen\/shipyard\/)\.[g]ithub\/workflows\/(publish-release|scan-for-key)[.]ya?ml(@[^\/]+)?$/) {
   if(reference~/\/publish-release[.]ya?ml(@[^\/]+)?$/)print "fact\tpublish\t-"
   if(reference~/\/scan-for-key[.]ya?ml(@[^\/]+)?$/)print "fact\tscan-key\t-"
  }
  if(path~/\/steps\/[0-9]+\/uses$/ &&
     reference~/^(softprops\/action-gh-release|ncipollo\/release-action|actions\/create-release)@/ &&
     values[position "/with/body_path"]!="")print "fact\tbody-path\t-"
  if(path~/\/steps\/[0-9]+\/uses$/ && reference~/^actions\/(upload|download)-artifact@/ &&
     values[position "/with/path"]~/[.]pkg([\r\n]|$)/)print "fact\tpackage-artifact\t-"
  if(path~/^[$]\/jobs\/[^\/]+\/uses$/ &&
     reference~/\/publish-release[.]ya?ml(@[^\/]+)?$/ && values[position "/with/assets"]~/[.]pkg([ \t\r\n]|$)/)
   print "fact\tpackage-artifact\t-"
 }
}
