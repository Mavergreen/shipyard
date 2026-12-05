# platform: host-agnostic
# spec: tests/maintainer-tests-runner-test.sh -- resolve a named box to a unique list of relative shell and Bats suites.
/^[[:space:]]*#/ || NF==0 {next}
NF!=2 || $1!~/^[A-Za-z0-9_.-]+$/ ||
 $2!~/^tests\/[A-Za-z0-9_-][A-Za-z0-9_.-]*(\/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*[.](sh|bats)$/ ||
 seen[$1,$2]++ {bad=1;next}
$1==box {print $2}
END {exit bad?2:0}
