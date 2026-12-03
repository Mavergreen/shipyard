# platform: host-agnostic
# spec: tests/policy-compatibility-batch-test.sh -- each native child must acknowledge one strict measurement of the actual artifact and the same source declarations before its events count.
function number(s){return s~/^[0-9]+$/ && length(s)<=10 && s+0<=2147483647}
FILENAME==ARGV[1] {n++;split($0,fact,/ +/);type=fact[2];sub(/:.*/,"",type);declarations[n]=type;next}
FNR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-compatibility-measurement/v1")bad=1;next}
{
 if(done){bad=1;next}
 if($1=="end"){if(NF!=2 || !number($2) || $2+0!=records)bad=1;done=1;next}
 records++
 if($1=="identity") {
  if(NF!=3 || identities[$2]++)bad=1
  if($2=="execution-authority"){if($3!="none")bad=1}
  else if($2=="artifact-sha256"){if($3!=artifact)bad=1}
  else if($2=="declarations-sha256"){if($3!=source)bad=1}
  else if($2=="objc-mode"){if($3!="strict")bad=1}
  else bad=1
 } else if($1=="event") {
  if(NF!=3 || $2!~/^(sdk-pin|objc-api)$/ || !number($3) || $3+0<1 || declarations[$3]!=$2 || seen[$3]++)bad=1
  if($2=="sdk-pin")sdk++
  print
 } else if($1=="observation") {
  if(NF!=6 || observed++ || $2!="artifact" || $3!=(status==0 ? "pass" : "fail") || $4!=1 || !number($5) || $5+0>1 || !number($6) || $6+0>1)bad=1
  excused=$5;measured=$6;verdict=$3
 } else bad=1
}
END {
 if(sdk!=excused || !done || observed!=1 || identities["execution-authority"]!=1 || identities["artifact-sha256"]!=1 || identities["declarations-sha256"]!=1 || identities["objc-mode"]!=1)bad=1
 if(!bad)print "observation\t" id "\t" verdict "\t" excused "\t" measured
 exit bad ? 2 : 0
}
