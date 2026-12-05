# platform: host-agnostic
# spec: tests/policy-maintainer-capture-test.sh -- check strict runner completion against every selected suite and its exit status.
FILENAME==ARGV[1] {
 if(seen[$0]++)bad=1
 suites[++n]=$0
 next
}
done {bad=1;next}
/^    [|] / {if(!failed_output)bad=1;next}
$1~/^(PASS|FAIL|SKIP)$/ {
 failed_output=($1=="FAIL")
 if(++i>n || suites[i]!=$2 || ($1=="PASS" && NF!=2) || ($1!="PASS" && NF<3))bad=1
 verdict[i]=$1
 counts[$1]++
 next
}
$1=="maintainer-tests" {
 summary="maintainer-tests " box ": " (counts["PASS"]+0) " passed, " (counts["FAIL"]+0) " failed, " (counts["SKIP"]+0) " skipped"
 if($0!=summary)bad=1
 done=1
 next
}
{bad=1}
END {
 failed=(counts["FAIL"]+counts["SKIP"]>0)
 if(bad || !done || !n || i!=n || execution!=failed)exit 2
 for(i=1;i<=n;i++)
  printf "result\tshipyard-maintainer-host-tests\t%s\t%s:%s\tmaintainer runner reported %s\t-\n", \
   (verdict[i]=="PASS"?"pass":"fail"),box,suites[i],verdict[i]
 exit failed
}
