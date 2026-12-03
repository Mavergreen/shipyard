# platform: host-agnostic
# spec: tests/policy-compatibility-batch-test.sh and tests/policy-compatibility-result-test.sh -- native execution and independent consumption share one closed input frame grammar.
 function field(s,t){t=s;gsub(/%25/,"",t);return s!="" && t!~/%|[\r\001-\037]/}
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-compatibility-inputs/v1")bad=1;next}
 {if(done){bad=1;next};if($1=="end"){if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n)bad=1;done=1;next}
  n++
  if($1=="artifact") {
   if(NF!=5 || $2!~/^[a-z][a-z0-9-]*$/ || ids[$2]++ || !field($3) || $3~/^-/ || $4!~/^(x86_64|arm64|arm64 x86_64)$/ || !field($5) || $5~/^-/)bad=1
   count++;print > artifacts
  } else if($1=="context") {
   if(NF!=4 || $3!~/^(references|build-evidence|provider-prefix|source-receipt|source-root|crate-sources|sdk-root|link-map|object-dirs|dsym|root-kind)$/ || seen[$2 SUBSEP $3]++ || !field($4))bad=1
   if($3=="root-kind" && $4!~/^(tree|volume)$/)bad=1
   context_ids[$2]=1;print > contexts
  } else bad=1
 }
 END{for(id in context_ids)if(!(id in ids))bad=1;exit (bad || !done || !count) ? 2 : 0}
