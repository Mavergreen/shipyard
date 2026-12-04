# platform: host-agnostic
# spec: tests/ingredient-pins-test.sh -- classify paths from the actual push filter and the selected reusable workflow job.
BEGIN {FS="\t"; filter="$/on/push/paths"}
function decode(s) {gsub(/%09/,"\t",s);gsub(/%0A/,"\n",s);gsub(/%0D/,"\r",s);gsub(/%25/,"%",s);return s}
function finish(value,message) {print "ingredient-pins: " message > "/dev/stderr";failed=1;exit 2}
FILENAME==model {
 if($1!~/^(map|list|scalar)$/)next
 path=$2;kind[path]=$1;type[path]=$3;value[path]=decode($4)
 if(index(path,filter "/")==1)filter_count++
 if(path~/^\$\/jobs\/[^\/]+\/uses$/ && $1=="scalar" && $3=="string" &&
    tolower(value[path])~/^mavergreen\/shipyard\/[.]github\/workflows\/repackage-on-ingredient-bump[.]yml@[^[:space:]@]+$/) {
  caller=path;sub(/\/uses$/, "", caller);callers++
 }
 next
}
{files[++file_count]=$0}
END {
 if(failed)exit 2
 if(callers>1)finish("cannot-verify","multiple reusable repackage jobs")
 if(callers==0)exit 0
 own_field=caller "/with/own-upstream-paths"
 if(own_field in kind) {
  if(kind[own_field]!="scalar" || type[own_field]!="string" || index(value[own_field],"\044{{"))
   finish("cannot-verify","own-upstream-paths must be a literal string")
  owner_count=own_selectors(value[own_field],owners,exclude)
  if(owner_count<0)finish("cannot-verify",own_error)
 }
 if(own_only) {for(i=1;i<=owner_count;i++)print owners[i];exit 0}
 if("$/on/push/paths-ignore" in kind)finish("cannot-verify","a repackage caller requires an explicit inclusion filter")
 if(!(filter in kind))exit 0
 if(kind[filter]!="list" || filter_count==0)finish("cannot-verify","paths must be a nonempty list")
 for(i=0;i<filter_count;i++) {
  entry_path=filter "/" i
  if(kind[entry_path]!="scalar" || type[entry_path]!="string")finish("cannot-verify","paths must contain strings")
  item=value[entry_path];negative[i]=(substr(item,1,1)=="!")
  if(negative[i])item=substr(item,2);else positive=1
  compiled[i]=pattern(item)
 }
 if(!positive)finish("cannot-verify","paths lacks a positive inclusion")
 for(f=1;f<=file_count;f++) {
  file=files[f];selected=0
  for(i=0;i<filter_count;i++)if(file~compiled[i])selected=!negative[i]
  if(!selected || ((file in exclude) && exclude[file]==""))continue
  print file ((file in exclude)?":" exclude[file]:"")
 }
}
