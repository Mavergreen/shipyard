# platform: host-agnostic
# spec: tests/policy-fetch-pinned-test.sh -- build fetch checks select actual shell and container fields from typed YAML.
BEGIN {FS="\t"}
$1=="scalar" && $3=="string" {
 if($2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/(run|with\/prepare)$/ || $2~/^[$]\/runs\/steps\/[0-9]+\/run$/)
  print "shell\t" $5 "\t" $4
 if($2~/^[$]\/jobs\/[^\/]+\/(container(\/image)?|services\/[^\/]+(\/image)?)$/ ||
    $2~/^[$]\/services\/[^\/]+\/image$/)
  print "image\t" $5 "\t" $4
}
