# platform: host-agnostic
# spec: tests/test-plan-ctest-test.sh -- every configured CTest observation, including duplicate human names, has a distinct bound ordinal.
BEGIN {FS=OFS="\t";max=-1}
$1=="map" && $2=="$" {root++}
$1=="list" && $2=="$/tests" {tests++}
$1=="map" && $2 ~ /^[$]\/tests\/[0-9]+$/ {split($2,p,"/");i=p[3]+0;maps[i]++;if(i>max)max=i}
$1=="scalar" {
  if($2=="$/kind") {if($3!="string" || $4!="ctestInfo")bad=1;kind++}
  if($2=="$/version/major") {if($3!="number" || $4!="1")bad=1;major++}
  if($2=="$/version/minor") {if($3!="number" || $4!="0")bad=1;minor++}
  if($2 ~ /^[$]\/tests\/[0-9]+\/name$/) {split($2,p,"/");i=p[3]+0;if($3!="string" || $4=="" || named[i]++)bad=1;name[i]=$4}
  if($2 ~ /^[$]\/tests\/[0-9]+\/command\/[0-9]+$/) {
    split($2,p,"/");i=p[3]+0;j=p[5]+0
    if($3!="string" || j!=commands[i]++ || (j==0 && $4==""))bad=1
    if(j==0)command_zero[i]=$4
  }
  if($2 ~ /^[$]\/tests\/[0-9]+\/properties\/[0-9]+\/name$/) {split($2,p,"/");property_name[p[3],p[5]]=$4}
  if($2 ~ /^[$]\/tests\/[0-9]+\/properties\/[0-9]+\/value$/ && $3=="string") {split($2,p,"/");property_value[p[3],p[5]]=$4}
  if($2 ~ /^[$]\/tests\/[0-9]+\/properties\/[0-9]+\/name$/ && $4=="DISABLED") {split($2,p,"/");disabled_key[p[3],p[5]]=1}
  if($2 ~ /^[$]\/tests\/[0-9]+\/properties\/[0-9]+\/value$/ && $3=="boolean" && $4=="true") {split($2,p,"/");true_value[p[3],p[5]]=1}
}
END {
  if(root!=1 || tests!=1 || kind!=1 || major!=1 || minor!=1)bad=1
  for(i=0;i<=max;i++)if(maps[i]!=1 || named[i]!=1)bad=1
  if(bad) {print "ctest-model: unsupported version, malformed test, or unavailable configured command" > "/dev/stderr";exit 2}
  for(k in disabled_key)if(true_value[k]) {split(k,p,SUBSEP);disabled[p[1]+0]=1}
  for(k in property_name)if(property_name[k]=="WORKING_DIRECTORY") {split(k,p,SUBSEP);directory[p[1]+0]=property_value[k]}
  for(i=0;i<=max;i++)print "ctest:" i ":" name[i],(disabled[i] ? "disabled" : (!commands[i] ? "unavailable" : "ready")),(commands[i] ? command_zero[i] : "-"),(directory[i]=="" ? "-" : directory[i])
}
