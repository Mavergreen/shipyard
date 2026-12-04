# platform: host-agnostic
# spec: tests/policy-variant-inputs-test.sh -- packaged variants each contribute a uniquely bound package-time declaration.
$1=="pkg" {packages[$2]=$3;next}
$1=="manifest" {
 prefix="/usr/local/mavergreen/" $5
 package_prefix[$2]=prefix
 package_by_prefix[prefix]=$2
 prefix_count[prefix]++
 next
}
$1=="build-info" {
 files[$2]=1
 if(NF!=4 || $3!~/^[a-z][a-z0-9_]*$/ || (($2 SUBSEP $3) in values))invalid[$2]=1
 values[$2,$3]=$4
}
END {
 for(pkg in packages)n++
 if(n<2)exit 0
 print "measured",n
 for(file in files) {
  variant=values[file,"variant"]
  if(invalid[file] || variant!~/^[a-zA-Z0-9_-]+$/ || file!="build-info-" variant ".txt") {
   print "fail",file " has invalid fields or a variant inconsistent with its filename"
   continue
  }
  pkg=values[file,"pkg"]
  prefix=values[file,"prefix"]
  if(pkg=="" && prefix_count[prefix]==1)pkg=package_by_prefix[prefix]
  if(!(pkg in packages) || (prefix!="" && package_prefix[pkg]!=prefix)) {
   print "fail",file " does not identify a unique shipped package and installed prefix"
   continue
  }
  if(bound[pkg]++)print "fail",file " repeats the build record for " pkg
 }
 for(pkg in packages) {
  if(!bound[pkg])print "fail",pkg " has no matching build record"
  if((packages[pkg] "")!=(version ""))print "fail",pkg " has version " packages[pkg] ", expected " version
 }
}
