# platform: host-agnostic
# spec: tests/policy-toolchain-release-assets-test.sh -- bind the complete supplied asset array to one stable Clang release.
BEGIN{FS=OFS="\t"}
function field(path,kind) {
 if(types[path]!=kind)bad=1
 return values[path]
}
$2=="$/assets" && $1=="list" {lists++;next}
$2~/^[$]\/assets\/[0-9]+$/ && $1=="map" {items[$2]=1;n++;next}
$1=="scalar" {types[$2]=$3;values[$2]=$4}
END {
 id=field("$/id","number");tag=field("$/tag_name","string")
 api="https://api.github.com/repos/" repository "/releases/" id
 html="https://github.com/" repository "/releases/tag/" tag
 base="https://github.com/" repository "/releases/download/" tag "/"
 if(id!~/^[1-9][0-9]*$/ || tag!~/^22[.][0-9]+[.][0-9]+-mavericks[.][0-9]+$/ ||
    field("$/url","string")!=api || field("$/html_url","string")!=html ||
    field("$/draft","boolean")!="false" || field("$/prerelease","boolean")!="false" ||
    lists!=1 || !n)bad=1
 print "release",id,tag
 for(i=0;i<n;i++) {
  path="$/assets/" i
  if(!(path in items)) {bad=1;continue}
  id=field(path "/id","number");name=field(path "/name","string");state=field(path "/state","string")
  size=field(path "/size","number");digest=field(path "/digest","string");url=field(path "/browser_download_url","string")
  if(id!~/^[1-9][0-9]*$/ || seen_id[id]++ || name!~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/ || seen_name[name]++ ||
     state!="uploaded" || size!~/^(0|[1-9][0-9]*)$/ || digest!~/^sha256:[a-f0-9]+$/ || length(digest)!=71 ||
     url!=base name)bad=1
  print "asset",name,size,substr(digest,8)
 }
 exit bad ? 2 : 0
}
