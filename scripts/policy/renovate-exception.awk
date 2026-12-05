# platform: host-agnostic
# spec: tests/policy-automerge-exception-test.sh -- inspect actual Renovate override fields and require package-rule scope and a reason.
BEGIN{FS="\t"}
function nonblank(text) {
 gsub(/%0[9AD]|[[:space:]]/,"",text)
 return text!=""
}
function matcher(name) {
 return name~/^match(BaseBranches|Categories|Confidence|CurrentAge|CurrentValue|CurrentVersion|Datasources|DepNames|DepTypes|FileNames|Jsonata|Managers|NewValue|PackageNames|Repositories|SourceUrls|UpdateTypes)$/
}
!description_only && $2=="$/automerge" && ($1!="scalar" || $3!="boolean" || $4!="true") {bad=1}
!description_only && $2~/\/ignoreTests$/ {
 if($1!="scalar" || $3!="boolean")bad=1
 else if($4=="true")bypass=1
}
$2~/^[$]\/packageRules\/[0-9]+\// {
 n=split($2,parts,"/");index_number=parts[3];key=parts[4]
 if(n==4 && key=="automerge") {
  touched[index_number]=1
  if(!description_only && ($1!="scalar" || $3!="boolean"))bad=1
 }
 if(n==4 && key=="description" && $1=="scalar" && $3=="string" && nonblank($4))reason[index_number]=1
 if($1=="scalar" && $3=="string" && nonblank($4) && matcher(key) &&
     (n==4 || (n==5 && parts[5]~/^[0-9]+$/)))scope[index_number]=1
}
END {
 for(i in touched)if(!reason[i] || (!description_only && !scope[i]))bad=1
 if(bad)exit 1
 if(!description_only)print bypass ? "ignore-tests" : "test-gated"
}
