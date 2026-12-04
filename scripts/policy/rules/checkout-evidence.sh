#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-checkout-evidence-test.sh -- verify observability after the evaluator has checked each registered runner's complete verdict frame.
set -eu
[ "$#" = 3 ] && [ "$1" = cannot-verify-blocked ] && [ "$2" = --results ] && [ -f "$3" ] || exit 2
LC_ALL=C awk -F '\t' '
 $1=="result" {
  if($3=="blocked")blocked++
  else if($3!="not-applicable")measured++
 }
 END {
  print "schema\tshipyard-policy/v1"
  if (blocked)
   print "result\tcannot-verify-blocked\tblocked\t.\t" blocked " checkout verdicts lack required proof\tresolve the named checkout blockers"
  else if (!measured)
   print "result\tcannot-verify-blocked\tblocked\t.\tno applicable checkout evidence\trestore checkout subjects and registered rule coverage"
  else
   print "result\tcannot-verify-blocked\tpass\t.\t" measured " measured checkout verdicts with no unavailable proof\t-"
  print "end\t1"
 }
' "$3"
