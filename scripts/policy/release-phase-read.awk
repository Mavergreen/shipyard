# platform: host-agnostic
# spec: tests/policy-conformance-before-sign-test.sh -- partial agreement requires both a complete phase request and its exact typed selected-byte inventory.
BEGIN {FS="\t";OFS="\t"}
function hash(s) {return length(s)==64 && s !~ /[^a-f0-9]/}
function identity_ok(k,s, measured) {
 if(k~/^(release-plan-sha256|source-snapshot-sha256|declarations-sha256|policy-code-sha256|helper-tree-sha256|complete-inventory-sha256)$/ || (measured && k~/^(expected-inventory-sha256|dist-content-sha256)$/))return hash(s)
 if(k=="product")return s~/^[a-z0-9][a-z0-9-]*$/
 if(k=="repository")return s~/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/
 if(k=="version")return s~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/
 if(k=="execution-authority")return s=="none"
 if(k=="phase")return s~/^(before-sign|final)$/
 return 0
}
FILENAME==ARGV[1] {
 if(FNR==1) {if(NF!=2 || $1!="schema" || $2!="shipyard-release-phase/v1")bad=1;next}
 if(done)bad=1
 if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n)bad=1;done=1;next}
 n++
 if($1=="identity") {
  if(NF!=3 || seen[$2]++ || !identity_ok($2,$3,0))bad=1
  v[$2]=$3
 } else if($1=="subject") {
  if(NF!=7 || $2!~/^[a-z][a-z0-9-]*$/ || roles[$2]++ || paths[$4]++ || $3!~/^(package|standalone|feed|notes|build-info|program|data)$/ || $5!~/^(x86_64|arm64|universal|-)$/)bad=1
  if($4=="" || $4!~/^[A-Za-z0-9._+\/ -]+$/ || $4~/^\// || $4~/(^|\/)\.\.?($|\/)/ || $4~/\/\/|\/$/)bad=1
  kinds[++ns]=$3;asset[ns]=$4;state[ns]=$6;owner[ns]=$7
  wanted_role[$4]=$2;wanted_kind[$4]=$3;wanted_target[$4]=$5;wanted_state[$4]=$6
 } else bad=1
 next
}
FILENAME==ARGV[2] {
 if(FNR==1) {if(NF!=2 || $1!="schema" || $2!="shipyard-artifact-inventory-before-sign/v1")bad=1;next}
 if(measured_done)bad=1
 if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=mn)bad=1;measured_done=1;next}
 mn++
 if($1=="identity") {
  if(NF!=3 || measured_seen[$2]++ || !identity_ok($2,$3,1))bad=1
  measured[$2]=$3
 } else if($1=="artifact") {
  if(NF!=7 || measured_roles[$2]++ || measured_paths[$4]++ || wanted_state[$4]!="selected" || wanted_role[$4]!=$2 || wanted_kind[$4]!=$3 || wanted_target[$4]!=$5 || $6!~/^[0-7]+$/ || length($6)>4 || !hash($7))bad=1
  nm++
 } else bad=1
 next
}
END {
 split("product repository version release-plan-sha256 source-snapshot-sha256 declarations-sha256 policy-code-sha256 helper-tree-sha256 execution-authority phase complete-inventory-sha256",keys," ")
 for(i=1;i<=11;i++)if(seen[keys[i]]!=1 || measured_seen[keys[i]]!=1 || measured[keys[i]]!=v[keys[i]])bad=1
 if(measured_seen["expected-inventory-sha256"]!=1 || measured_seen["dist-content-sha256"]!=1 || measured["expected-inventory-sha256"]!=phase_sha256 || !hash(phase_sha256))bad=1
 if(!done || !measured_done || !ns || v["phase"]!=expected_phase)bad=1
 if(v["version"]!=expected_version) {bad=1;reason="version mismatch"}
 for(i=1;i<=ns;i++) {
  want_state="selected";want_owner=(v["phase"]=="final"?"final-artifacts":"artifact")
  if(v["phase"]=="before-sign" && kinds[i]~/^(feed|notes)$/) {want_state="deferred";want_owner=(kinds[i]=="feed"?"sign":"notes")}
  else {selected++;if(measured_paths[asset[i]]!=1)bad=1}
  if(state[i]!=want_state || owner[i]!=want_owner)bad=1
 }
 if(bad || !selected || nm!=selected) {print "release-phase-read: invalid or incomplete phase request/inventory" (reason!=""?": " reason:"") > "/dev/stderr";exit 2}
 for(i=1;i<=ns;i++)if(kinds[i]=="feed" && state[i]=="deferred")print "feed",asset[i]
}
