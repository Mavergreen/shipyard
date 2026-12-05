# platform: host-agnostic
# spec: tests/policy-action-version-current-test.sh -- enforce the reviewed action-specific major for generated workflow steps.
BEGIN {FS="\t"}
function fail(message) {
 print "scaffold: " workflow ": " message > "/dev/stderr"
 invalid=1
}
FILENAME==ARGV[1] {
 if($0~/^#|^$/)next
 if(NF!=2 || $1!~/^actions\/[a-z0-9][a-z0-9-]+$/ || $2!~/^v[1-9][0-9]*$/ || ($1 in major)){
  fail("invalid official Actions major catalog");next
 }
 major[$1]=$2
 entries++
 next
}
$2~/^\$\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ {
 if($1!="scalar" || $3!="string" || $4=="" || $4~/[$][{][{]/) {
  fail("step has an unreadable uses value");next
 }
 if(tolower($4)!~/^actions\//)next
 count=split($4,parts,"@")
 split(tolower(parts[1]),action,"/")
 name=action[1] "/" action[2]
 if(!(name in major)) {
  fail(name " has no reviewed major in the official Actions catalog");next
 }
 if(count!=2 || parts[2]!~("^" major[name] "([.][0-9]+[.][0-9]+)?$"))
  fail($4 " must use the reviewed " major[name] " major")
}
END {
 if(!entries)fail("official Actions major catalog is empty")
 exit invalid ? 1 : 0
}
