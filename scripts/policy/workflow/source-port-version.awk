# platform: host-agnostic
# spec: tests/shipyard-scaffold-test.sh -- compare the source port's two version consumers against the trusted scaffold roles.
BEGIN {FS="\t";build="$/jobs/build"}
$1~/^(scalar|map|list)$/ {
 file=(FILENAME==ARGV[1]?"expected":"actual")
 kind[file,$2]=$1
 type[file,$2]=$3
 value[file,$2]=$4
 if($2~/^[$]\/jobs\/build\/steps\/[0-9]+\/run$/) {
  step=$2;sub(/\/run$/,"",step)
  steps[file,++count[file]]=step
 }
}
function compact(text) {gsub(/[ \t]/,"",text);return text}
function bound_consumer(expected,actual, path,fields,key) {
 if(kind["actual",actual "/working-directory"]!="" || kind["actual",actual "/shell"]!="" ||
    (kind["actual",actual "/continue-on-error"]!="" &&
     (type["actual",actual "/continue-on-error"]!="boolean" || value["actual",actual "/continue-on-error"]!="false")) ||
    type["actual",actual "/env/VERSION"]!="string" ||
    compact(value["actual",actual "/env/VERSION"])!=compact(value["expected",expected "/env/VERSION"]) ||
    compact(value["actual",actual "/if"])!=compact(value["expected",expected "/if"]))return 0
 for(path in kind) {
  split(path,fields,SUBSEP)
  if(fields[1]!="actual" || index(fields[2],actual "/env/")!=1)continue
  key=substr(fields[2],length(actual "/env/")+1)
  if(key=="VERSION")continue
  if(key!="PRODUCT_NAME" || type["expected",expected "/env/PRODUCT_NAME"]!="string" ||
     type["actual",actual "/env/PRODUCT_NAME"]!="string" || value["actual",actual "/env/PRODUCT_NAME"]~/[$]/)return 0
 }
 if(type["expected",expected "/env/PRODUCT_NAME"]=="string" &&
    (type["actual",actual "/env/PRODUCT_NAME"]!="string" || value["actual",actual "/env/PRODUCT_NAME"]==""))return 0
 return 1
}
END {
 if(type["actual",build "/needs"]!="string" || value["actual",build "/needs"]!="version-check" ||
    kind["actual",build "/if"]!="" || kind["actual",build "/continue-on-error"]!="" ||
    kind["actual",build "/env"]!="" || kind["actual",build "/container"]!="" ||
    kind["actual",build "/services"]!="" || kind["actual",build "/strategy"]!="" ||
    kind["actual",build "/defaults"]!="" || kind["actual","$/defaults"]!="" || kind["actual","$/env"]!="")exit 2
 for(i=1;i<=count["expected"];i++) {
  expected=steps["expected",i]
  name=value["expected",expected "/name"]
  if(name!="Archive the committed port source" && name!="Render the release body")continue
  roles++
  matches=0
  for(j=1;j<=count["actual"];j++) {
   actual=steps["actual",j]
   if(value["actual",actual "/run"]!=value["expected",expected "/run"])continue
   matches++
   if(!bound_consumer(expected,actual))exit 2
  }
  if(matches!=1)exit 2
 }
 if(roles!=2)exit 2
}
