# platform: host-agnostic
# spec: tests/policy-git-repository-test.sh tests/policy-fleet-boundary-test.sh tests/policy-remote-test.sh -- one literal repository-name and origin grammar serves every native metadata boundary.
function github_repository_valid(value, parts,n) {
 n=split(value,parts,"/")
 return n==2 && parts[1]~/^[A-Za-z0-9_-][A-Za-z0-9_.-]*$/ &&
  parts[2]~/^[A-Za-z0-9_.-]+$/ && parts[2]!="." && parts[2]!=".."
}
function github_repository_origin(value, name) {
 name=value
 if(name~/^https:\/\/github[.]com\//)sub(/^https:\/\/github[.]com\//,"",name)
 else if(name~/^git@github[.]com:/)sub(/^git@github[.]com:/,"",name)
 else if(name~/^ssh:\/\/git@github[.]com\//)sub(/^ssh:\/\/git@github[.]com\//,"",name)
 else return ""
 sub(/[.]git$/,"",name)
 return github_repository_valid(name)?name:""
}
github_repository_query!="" {
 github_repository_lines++
 if(github_repository_query=="origin")github_repository_result=github_repository_origin($0)
 else if(github_repository_query=="name" && github_repository_valid($0))github_repository_result=$0
 else github_repository_bad=1
 if(github_repository_result=="")github_repository_bad=1
 next
}
END {
 if(github_repository_query!="") {
  if(github_repository_lines!=1 || github_repository_bad)exit 2
  print github_repository_result
 }
}
