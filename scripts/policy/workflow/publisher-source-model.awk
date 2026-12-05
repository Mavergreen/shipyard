# platform: host-agnostic
# spec: tests/policy-shared-publisher-only-test.sh -- bind release uses to typed workflow jobs, steps, and composite action steps.
BEGIN {FS="\t"}
$1=="map" && decode($2)=="$/jobs/publish" {print "publish-job\t" $2 "\t-"}
$1=="scalar" {
 path=decode($2)
 if(path~/^[$]\/jobs\/[^\/]+\/uses$/)print "job\t" enc(path) "\t" $4
 if(path~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/uses$/ ||
    path~/^[$]\/runs\/steps\/[0-9]+\/uses$/)print "step\t" enc(path) "\t" $4
}
END {if(failed)exit 2}
