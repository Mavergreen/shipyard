# platform: host-agnostic
# spec: tests/policy-remote-test.sh -- organization eligibility requires complete selection and shadowing facts; metadata never proves runtime validity.
BEGIN {FS="\t";OFS="\t"}
$1=="map" {if($2!="$" || root++)bad=1;next}
$1=="list" {bad=1;next}
$1=="scalar" {
 p=$2;if(seen[p]++)bad=1;n++
 if(p=="$/name") {if($3!="string" || $4!="SPARKLE_PRIVATE_KEY")bad=1}
 else if(p=="$/visibility") {if($3!="string" || $4!~/^(selected|all|private)$/)bad=1;visibility=$4}
 else if(p=="$/repository_id") {if($3!="number" || $4!~/^[1-9][0-9]*$/)bad=1}
 else if(p~/^\$\/(repository_private|selected_repository|repository_shadow)$/) {if($3!="boolean" || $4!~/^(true|false)$/)bad=1;value[p]=$4}
 else bad=1
}
END {
 if(bad || root!=1 || n!=6) {print "blocked","secret-eligibility-needs-scope-evidence","-";exit}
 if(value["$/repository_shadow"]=="true") {print "fail","resolve-repository-signing-key-shadow","-";exit}
 if(visibility=="all" || (visibility=="private" && value["$/repository_private"]=="true") || (visibility=="selected" && value["$/selected_repository"]=="true")) {print "pass","-","-";exit}
 if(visibility=="selected") {print "fail","grant-secret-repository","grant-secret-repository";exit}
 print "blocked","secret-visibility-adapter-required","-"
}
