#!/bin/sh
# platform: host-agnostic
# spec: tests/release-plan-test.sh -- complete release plans cannot silently lose mandatory proofs.
set -eu
[ $# = 1 ] && [ -f "$1" ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
w=$(mktemp "${TMPDIR:-/tmp}/release-plan-format.XXXXXX");trap 'rm -f "$w"' EXIT
LC_ALL=C tr -d '\000' < "$1" > "$w";cmp -s "$1" "$w" || exit 2
LC_ALL=C awk -F '\t' -f "$SELF/github-repository.awk" -f - "$w" <<'AWK'
 function hash(s) {return length(s)==64 && s !~ /[^a-f0-9]/}
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-release-plan/v1")bad=1;next}
 {
  if(done)bad=1
  if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n)bad=1;done=1;next};n++
  if($1=="identity") {
   if(NF!=3 || ids[$2]++)bad=1;v[$2]=$3
   if($2~/^(source-snapshot-sha256|context-sha256|version-facts-sha256|helper-tree-sha256|policy-code-sha256)$/) {if(!hash($3))bad=1}
   else if($2=="product") {if($3!~/^[a-z0-9][a-z0-9-]*$/)bad=1}
   else if($2=="repository") {if(!github_repository_valid($3))bad=1}
   else if($2=="model") {if($3!~/^(auto-cut|deliberate)$/)bad=1}
   else if($2=="state") {s=$3;if(s!="-"){sub(/^v1:sha256:/,"",s);if(s==$3 || !hash(s))bad=1}}
   else if($2=="version") {if($3!~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/)bad=1}
   else if($2=="mode") {if($3!~/^(auto|local)$/)bad=1}
   else if($2=="publish") {if($3!~/^(yes|no|blocked)$/)bad=1}
   else if($2=="reason") {if($3!~/^(feedback-only|explicit-dispatch|new-upstream|existing-upstream|release-observation-unavailable|already-released|unreadable-marker|counter-shipping|counter-nonshipping)$/)bad=1}
   else if($2=="execution-authority") {if($3!="none")bad=1}
   else if($2~/^(package|modern-smoke)$/) {if($3!~/^(true|false)$/)bad=1}
   else bad=1
  } else if($1=="stage") {
   if(NF!=5 || stages[$2]++ || $3!~/^(required|skipped)$/)bad=1
   status[$2]=$3;needs[$2]=$4;when[$2]=$5
  } else bad=1
 }
 END {
  split("product repository model source-snapshot-sha256 context-sha256 version-facts-sha256 helper-tree-sha256 policy-code-sha256 state version mode publish reason execution-authority package modern-smoke",keys," ")
  for(i=1;i<=16;i++)if(ids[keys[i]]!=1)bad=1
  split("source build portable-tests artifact runtime notes state sign scan modern-smoke final-artifacts publish",keys," ")
  for(i=1;i<=12;i++)if(stages[keys[i]]!=1)bad=1
  for(s in stages)if(s!~/^(source|build|portable-tests|artifact|runtime|notes|state|sign|scan|modern-smoke|final-artifacts|publish)$/)bad=1
  counter=(v["state"]=="-")
  if(counter) {
   if(v["product"]!="shipyard" || tolower(v["repository"])!="mavergreen/shipyard" ||
      v["model"]!="auto-cut" || v["mode"]!="auto" || v["package"]!="true" ||
      v["version"]!~/^[0-9]+[.][0-9]+[.][0-9]+$/ ||
      !(v["publish"]=="yes" && v["reason"]=="counter-shipping" ||
        v["publish"]=="no" && v["reason"]=="counter-nonshipping"))bad=1
  } else if(v["reason"]~/^counter-/)bad=1
  state_need=counter ? "" : ",state"
  if(needs["source"]!="-" || needs["build"]!="source" || needs["portable-tests"]!="build" || needs["artifact"]!="build" || needs["runtime"]!="artifact" || needs["notes"]!="build" || needs["state"]!="notes" || needs["sign"]!=("artifact" state_need) || needs["scan"]!="sign" || needs["modern-smoke"]!="sign" || needs["final-artifacts"]!=("sign,notes" state_need))bad=1
  pub="portable-tests,artifact,runtime,notes" state_need ",sign,scan,final-artifacts"
  smoke=(v["publish"]=="yes" && v["modern-smoke"]=="true")
  if(smoke)pub=pub ",modern-smoke"
  if(needs["publish"]!=pub)bad=1
  for(s in stages) {
   expected=(s~/^(source|build|portable-tests|artifact|runtime)$/ || (v["publish"]=="yes" && !(counter && s=="state") && (s!="modern-smoke" || smoke))) ? "required" : "skipped"
   if(status[s]!=expected || when[s]!=(s=="scan" ? "after-attempt" : "success"))bad=1
  }
  if(!done)bad=1;exit bad ? 2 : 0
 }
AWK
