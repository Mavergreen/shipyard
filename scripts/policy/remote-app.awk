# platform: host-agnostic
# spec: tests/policy-remote-app-test.sh -- current installation facts establish scoped metadata access, never token minting or successful workflow execution.
BEGIN {FS="\t";OFS="\t"}
metadata_prefix!="" {
 if($2!=metadata_prefix && index($2,metadata_prefix "/")!=1)next
 $2="$" substr($2,length(metadata_prefix)+1)
}
$1=="map" {if($2=="$")root++;else if($2=="$/permissions")permissions++;else bad=1;next}
$1=="list" {bad=1;next}
$1=="scalar" {
 p=$2;if(seen[p]++)bad=1
 if(p=="$/schema") {if($3!="string" || $4!="github-app-access-metadata/v1")bad=1;n++}
 else if(p~/^\$\/(repository_id|organization_id|installation_id|app_id)$/) {if($3!="number" || $4!~/^[1-9][0-9]*$/)bad=1;if(p=="$/installation_id")installation=$4;n++}
 else if(p=="$/app_slug") {if($3!="string" || $4!=slug)bad=1;n++}
 else if(p=="$/repository_selection") {if($3!="string" || $4!~/^(selected|all)$/)bad=1;selection=$4;n++}
 else if(p~/^\$\/(selected_repository|suspended)$/) {if($3!="boolean" || $4!~/^(true|false)$/)bad=1;v[p]=$4;n++}
 else if(p~/^\$\/permissions\/[a-z_]+$/) {if($3!="string" || $4!~/^(read|write|admin)$/)bad=1;v[p]=$4}
 else bad=1
}
END {
 if(bad || root!=1 || permissions!=1 || n!=9 || locator!="app-installation-metadata:" repository "/" installation || (selection=="all" && v["$/selected_repository"]!="true")) {print "blocked","app-access-needs-complete-installation-metadata","-";exit}
 if(v["$/suspended"]=="true") {print "fail","resolve-existing-app-suspension","-";exit}
 if(v["$/permissions/contents"]!="write" || v["$/permissions/metadata"]!="read") {print "fail","review-existing-app-permissions","-";exit}
 if(v["$/selected_repository"]!="true") {print "fail","grant-existing-app-repository-access","grant-app-repository";exit}
 print "pass","-","-"
}
