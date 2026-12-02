# platform: host-agnostic
# spec: tests/test-evidence-ctest-test.sh -- native CTest controller accounting and child output are distinct; child success text cannot forge the controller's result.
BEGIN {prefix=index_number ": "}
index($0,prefix)==1 {print substr($0,length(prefix)+1) > ENVIRON["CTEST_CHILD_LOG"];next}
/^[ \t]*[0-9]+\/[0-9]+ Test #[0-9]+:/ {
 point=$0;sub(/^[ \t]*/,"",point)
 if(point!~/^1\/1 Test #/)bad=1
 id=point;sub(/^.*Test #/,"",id);sub(/:.*/,"",id)
 if(id+0!=index_number)bad=1
 points++
 if(point~/[ \t]Passed[ \t]+[0-9.]+[ \t]+sec[ \t]*$/)passed=1
 else if(point~/[*][*][*]Skipped[ \t]+[0-9.]+[ \t]+sec[ \t]*$/)skipped=1
 next
}
/^[0-9]+% tests passed(, [0-9]+ tests failed)? out of [0-9]+[ \t]*$/ {
 summary++;line=$0;sub(/^.* out of /,"",line);if(line+0!=1)bad=1
 if($0~/^100% tests passed(, 0 tests failed)? out of 1[ \t]*$/)success=1
}
END {
 if(bad || points!=1 || summary!=1)exit 2
 if(process_status!=0 || skipped)print "fail"
 else if(passed && success)print "pass"
 else exit 2
}
