# platform: host-agnostic
# spec: tests/policy-preset-roots-test.sh and tests/policy-consumer-presets-test.sh -- index native typed preset declarations once.
BEGIN{FS="\t"}
$1~/^(map|list|scalar)$/ {
 kind[$2]=$1
 if($1=="scalar") {type[$2]=$3;value[$2]=$4}
 if($2~/^[$]\/configurePresets\/[0-9]+\/name$/ && $3=="string") {
  path=$2;sub(/\/name$/,"",path)
  name_count[$4]++;presets[$4]=path
 }
}
