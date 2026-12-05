# platform: host-agnostic
# spec: tests/check-family-conventions-4-test.sh -- inspect translator options in native command-reader output.
BEGIN {FS="\t"}
$1=="start" {
 program=$4;sub(/.*\//,"",program)
 line=$3;option="";closed=0
 next
}
$1!="arg" || closed {next}
program=="arch" {
 if(option=="-arch") {
  if($3=="x86_64") {print line;closed=1}
  option="";next
 }
 if(option!="") {option="";next}
 if($3=="-x86_64") {print line;closed=1;next}
 if($3~/^-(e|u|arch)$/) {option=$3;next}
 if($3=="--" || $3!~/^-/)closed=1
 next
}
program=="softwareupdate" {
 if($3=="--")closed=1
 if($3=="--install-rosetta") {print line;closed=1}
}
