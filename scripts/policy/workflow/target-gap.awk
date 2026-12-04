# platform: host-agnostic
# spec: tests/policy-target-gap-test.sh -- observe only typed jobs, VM actions, publisher calls and direct needs.
BEGIN {FS=OFS="\t"}
$1=="map" && $2~/^\$\/jobs\/[^\/]+$/ {
 split($2,path,"/");print "job",path[3];next
}
$2~/^\$\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ {
 if($1!="scalar" || $3!="string")bad=1
 else if(tolower($4)~/^mavergreen\/mavericks-vm@[^@[:space:]]+$/) {
  split($2,path,"/");print "vm",path[3]
 }
 next
}
$2~/^\$\/jobs\/[^\/]+\/uses$/ && $1=="scalar" && $3=="string" {
 if(tolower($4)~/^(mavergreen\/shipyard\/\.github\/workflows\/publish-release[.]ya?ml@[^@[:space:]]+|[.]\/[.]github\/workflows\/publish-release[.]ya?ml)$/) {
  split($2,path,"/");print "publisher",path[3]
 }
 next
}
$2~/^\$\/jobs\/[^\/]+\/needs(\/[0-9]+)?$/ {
 split($2,path,"/")
 if($1=="list" && path[5]=="")next
 if($1!="scalar" || $3!="string" || $4!~/^[A-Za-z_][A-Za-z_0-9-]*$/)bad=1
 else print "needs",path[3],$4
}
END {exit bad ? 2 : 0}
