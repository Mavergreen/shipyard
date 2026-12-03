# platform: host-agnostic
# spec: tests/policy-registry-observation-test.sh -- only a closed completed native frame with matching process status can supply a per-rule verdict.
function number(s){return s~/^[0-9]+$/ && length(s)<=10 && s+0<=2147483647}
BEGIN {allowed["registry-unique"]=1;allowed["registry-name-safe"]=1;allowed["registry-line-identity"]=1;allowed["registry-cross-rows"]=1}
NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-registry-observations/v1")bad=1;next}
{
 if(done){bad=1;next}
 if($1=="end"){if(NF!=2 || !number($2) || $2+0!=records || records!=7)bad=1;done=1;next}
 records++
 if($1=="identity") {
  if(NF!=3 || observed || summarized || identities[$2]++)bad=1
  if($2=="execution-authority"){if($3!="none")bad=1}
  else if($2=="row-count"){if(!number($3))bad=1;rows=$3+0}
  else bad=1
 }else if($1=="result") {
  if(NF!=3 || summarized || !($2 in allowed) || seen[$2]++ || $3!~/^(pass|fail|blocked)$/)bad=1
  observed++;verdict[$2]=$3
  if($3=="fail")failed++
  if($3=="blocked")blocked++
 }else if($1=="summary") {
  if(NF!=2 || summarized++ || observed!=4 || $2!=(blocked ? "blocked" : (failed ? "fail" : "pass")))bad=1
 }else bad=1
}
END {
 for(id in allowed)if(seen[id]!=1)bad=1
 if(identities["execution-authority"]!=1 || identities["row-count"]!=1 || observed!=4 || summarized!=1 || !done)bad=1
 if(blocked && blocked!=4)bad=1
 if(!rows && blocked!=4)bad=1
 expected=(blocked ? 2 : (failed ? 1 : 0))
 if(producer_status !~ /^(0|1|2)$/ || producer_status!=expected)bad=1
 if(selected!="" && !(selected in allowed))bad=1
 if(bad)exit 2
 if(selected!="")print verdict[selected]
}
