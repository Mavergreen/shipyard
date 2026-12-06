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
# spec: tests/check-family-conventions-tree-order-test.sh -- mark literal, root-bound sites after an ordinary checkout and shared install.
function pres_tree_site(job,position,run, step,name,prior,i,checkout,install,reference) {
 if(values[job "/runs-on"]!~/^ubuntu-(latest|[0-9][0-9][.][0-9][0-9])$/ ||
    present[job "/if"] || present[job "/strategy"] || present[job "/container"] ||
    present["$/env/SHIPYARD_SCRIPTS"] || present[job "/env/SHIPYARD_SCRIPTS"] ||
    present[position "/env/SHIPYARD_SCRIPTS"] ||
    !pres_tree_step(job,position) ||
    run!~/^[ \t]*(sh[ \t]+|shipyard-cmake[ \t]+)/ ||
    run~/[\r\n;&|<>`'\\]/ || run~/[$][(]/)return ""
 name=job;sub(/^[$]\/jobs\//,"",name)
 if(name!~/^[A-Za-z_][A-Za-z0-9_-]*$/)return ""
 step=position;sub(/.*\//,"",step);step+=0
 for(i=0;i<step;i++) {
  prior=job "/steps/" i
  reference=tolower(values[prior "/uses"])
  if(reference~/^actions\/checkout@[^\/]+$/) {
   if(!pres_tree_step(job,prior) || present[prior "/with/repository"] ||
      present[prior "/with/path"])return ""
   checkout++;install=0
  }
  if(reference~/^mavergreen\/shipyard\/[.]github\/actions\/install@[^\/]+$/) {
   if(!pres_tree_step(job,prior) || checkout!=1)return ""
   install++
  }
 }
 return checkout==1 && install==1 ? name ":" step : ""
}
function pres_tree_step(job,position) {
 return !present[position "/if"] && !present[position "/continue-on-error"] &&
        pres_tree_setting("$/defaults/run/working-directory","dir") &&
        pres_tree_setting(job "/defaults/run/working-directory","dir") &&
        pres_tree_setting(position "/working-directory","dir") &&
        pres_tree_setting("$/defaults/run/shell","shell") &&
        pres_tree_setting(job "/defaults/run/shell","shell") &&
        pres_tree_setting(position "/shell","shell")
}
function pres_tree_setting(path,kind, value) {
 if(!present[path])return 1
 if(!strings[path])return 0
 value=values[path]
 return kind=="dir" ? (value=="." || value=="./") : (value=="bash" || value=="sh")
}
# spec: tests/policy-workflow-presence-test.sh -- legacy notes uses supported shell and checkout-relative path scopes.
function pres_notes_scope(job,position, field) {
 if(!legacy_notes)return "shell"
 if(present[position "/shell"])field=position "/shell"
 else if(present[job "/defaults/run/shell"])field=job "/defaults/run/shell"
 else if(present["$/defaults/run/shell"])field="$/defaults/run/shell"
 if(field!="" && (!strings[field] || values[field]!~/^(bash|sh)$/))return "shell"
 if(field=="" && values[job "/runs-on"]!~/^(ubuntu|macos)-(latest|[0-9]+([.][0-9]+)?)$/)return "shell"
 if(pres_tree_setting("$/defaults/run/working-directory","dir") &&
    pres_tree_setting(job "/defaults/run/working-directory","dir") &&
    pres_tree_setting(position "/working-directory","dir"))return "shell-notes-root"
 return "shell-notes-absolute"
}
$1=="map" || $1=="list" || $1=="scalar" {present[pres_decode($2)]=1}
$1=="scalar" {
 path=pres_decode($2);values[path]=pres_decode($4);raw[path]=$4
 if($3=="string")strings[path]=1
 if($3=="string" && path~/^[$]\/jobs\/[^\/]+\/(uses|steps\/[0-9]+\/(run|uses))$/)order[++n]=path
}
END {
 for(i=1;i<=n;i++) {
  path=order[i];job=path;sub(/\/(uses|steps\/.*)$/,"",job)
  position=path;sub(/\/(run|uses)$/,"",position)
  if(pres_disabled(job) || pres_disabled(position))continue
  if(path~/\/run$/) {print pres_notes_scope(job,position) "\t" raw[path] "\t" pres_tree_site(job,position,values[path]);continue}
  reference=tolower(values[path])
  if(path~/^[$]\/jobs\/[^\/]+\/uses$/ &&
     reference~/^([.]\/|mavergreen\/shipyard\/)\.[g]ithub\/workflows\/(publish-release|scan-for-key)[.]ya?ml(@[^\/]+)?$/) {
   if(reference~/\/publish-release[.]ya?ml(@[^\/]+)?$/)print "fact\tpublish\t-"
   if(reference~/\/scan-for-key[.]ya?ml(@[^\/]+)?$/)print "fact\tscan-key\t-"
  } else if(release_scan && path~/^[$]\/jobs\/[^\/]+\/uses$/)
   print "fact\tscan-key-callee-unresolved\t-"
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
