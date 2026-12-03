# platform: host-agnostic
# spec: tests/policy-release-phase-test.sh -- accept a completed native inventory, preserve every subject and distinguish deferred production from measured proof.
BEGIN {FS="\t";OFS="\t";phase=ENVIRON["SHIPYARD_RELEASE_PHASE"];complete=ENVIRON["SHIPYARD_COMPLETE_INVENTORY_SHA256"]}
function hash(s) {return length(s)==64 && s !~ /[^a-f0-9]/}
NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-release-inventory/v1")bad=1;next}
{
 if(done)bad=1
 if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n)bad=1;done=1;next}
 n++
 if($1=="identity") {
  if(NF!=3 || seen[$2]++)bad=1
  if($2~/^(release-plan-sha256|source-snapshot-sha256|declarations-sha256|policy-code-sha256|helper-tree-sha256)$/) {if(!hash($3))bad=1}
  else if($2=="product") {if($3!~/^[a-z0-9][a-z0-9-]*$/)bad=1}
  else if($2=="repository") {if($3!~/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/)bad=1}
  else if($2=="version") {if($3!~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/)bad=1}
  else if($2=="execution-authority") {if($3!="none")bad=1}
  else bad=1
  identities[++ni]=$0
 } else if($1=="subject") {
  if(NF!=5 || $2!~/^[a-z][a-z0-9-]*$/ || roles[$2]++ || paths[$4]++ || $3!~/^(package|standalone|feed|notes|build-info|program|data)$/ || $5!~/^(x86_64|arm64|universal|-)$/)bad=1
  if($4=="" || $4!~/^[A-Za-z0-9._+\/ -]+$/ || $4~/^\// || $4~/(^|\/)\.\.?($|\/)/ || $4~/\/\/|\/$/)bad=1
  subjects[++ns]=$0;kinds[ns]=$3
 } else bad=1
}
END {
 split("product repository version release-plan-sha256 source-snapshot-sha256 declarations-sha256 policy-code-sha256 helper-tree-sha256 execution-authority",keys," ")
 for(i=1;i<=9;i++)if(seen[keys[i]]!=1)bad=1
 if(!done || !ns || !hash(complete) || phase!~/^(before-sign|final)$/)bad=1
 for(i=1;i<=ns;i++) {
  state[i]="selected";owner[i]=(phase=="final"?"final-artifacts":"artifact")
  if(phase=="before-sign" && kinds[i]~/^(feed|notes)$/) {state[i]="deferred";owner[i]=(kinds[i]=="feed"?"sign":"notes")}
  else selected++
 }
 if(bad || !selected) {print "release-phase-inventory: incomplete inventory or no selected subjects" > "/dev/stderr";exit 2}
 print "schema","shipyard-release-phase/v1"
 for(i=1;i<=ni;i++)print identities[i]
 print "identity","phase",phase
 print "identity","complete-inventory-sha256",complete
 for(i=1;i<=ns;i++)print subjects[i],state[i],owner[i]
 print "end",ni+2+ns
}
