# platform: host-agnostic
# spec: tests/policy-line-bootstrap-cap-test.sh -- select the actual setup-go input from typed release steps.
BEGIN {FS="\t"}
$1~/^(map|list|scalar)$/ {shape[$2]=$1;type[$2]=$3;value[$2]=$4}
END {
 for(step in shape) {
  if(step!~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ || type[step]!="string" ||
     tolower(value[step])!~/^actions\/setup-go@/)continue
  path=step
  sub(/\/uses$/,"",path)
  if(!((path "/with/go-version") in shape) || ((path "/with/go-version-file") in shape) ||
     type[path "/with/go-version"]!="string")
   print path "\t-"
  else print path "\t" value[path "/with/go-version"]
 }
}
