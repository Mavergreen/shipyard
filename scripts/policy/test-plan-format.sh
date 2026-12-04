#!/bin/sh
# platform: host-agnostic
# spec: tests/test-plan-test.sh -- complete typed test plans retain blocked and deferred prerequisites in their summary.
set -eu
[ $# = 1 ] && [ -r "$1" ] || exit 2
w="$(mktemp "${TMPDIR:-/tmp}/test-plan-format.XXXXXX")"; finished=0
trap 'rc=$?; rm -f "$w"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
LC_ALL=C tr -d '\000' < "$1" > "$w" || exit 2
cmp -s "$1" "$w" || exit 2
LC_ALL=C awk -F '\t' '
  function field(s,t) {t=s;gsub(/%25|%09|%0A|%0D/,"",t);return t !~ /%|[\r\001-\010\013\014\016-\037]/}
  function hash(s) {return length(s)==64 && s !~ /[^a-f0-9]/}
  NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-test-plan/v1")bad=1;next}
  {
    if(done) {bad=1;next}
    for(i=1;i<=NF;i++)if(!field($i))bad=1
    if($1=="end") {if(NF!=2 || $2 !~ /^[0-9]+$/ || $2+0!=n)bad=1;done=1;next}
    n++
    if($1=="identity") {
      if(NF!=3 || ids[$2]++)bad=1;values[$2]=$3
      if($2 ~ /^(source-snapshot-sha256|capabilities-sha256|source-context-sha256|policy-code-sha256|helper-tree-sha256|plist-reader-sha256|macho-reader-sha256)$/) {if(!hash($3))bad=1}
      else if($2 ~ /^(ctest-json-sha256|ctest-executables-sha256|artifact-bindings-sha256|prepared-manifest-sha256|exemptions-sha256)$/) {if($3!="-" && !hash($3))bad=1}
      else if($2 ~ /^runtime-(os|os-version|kernel|process-arch|hardware-arch)$/) {if($3=="")bad=1}
      else if($2=="host") {if($3 !~ /^(Linux|Darwin)\/(x86_64|arm64)$/)bad=1}
      else if($2=="tier") {if($3 !~ /^(checkout|source|artifact|runtime)$/)bad=1}
      else bad=1
    } else if($1=="observation") {
      if(NF!=13 || seen[$2]++ || $3 !~ /^(selected|deferred|blocked|exempt-with-record)$/ || !hash($10) || ($11!="-" && !hash($11)) || ($12!="-" && !hash($12)))bad=1
      if($3=="deferred" && ($6=="" || $6=="-"))bad=1
      if($3=="selected" && $5~/(^|,)plist-reader(,|$)/)plist_needed=1
      if($3=="selected" && $5~/(^|,)macho-reader(,|$)/)macho_needed=1
      count[$3]++;statuses[$2]=$3
    } else if($1=="exemption") {if(NF!=10 || records[$2]++ || !hash($3) || !hash($4))bad=1}
    else if($1=="coverage") {if(NF!=3 || $3!="uncovered")bad=1;uncovered++}
    else if($1=="issue") {if(NF!=3 || $2!="blocked")bad=1;count["blocked"]++}
    else if($1=="prerequisite") {if(NF!=4 || $3!="deferred" || $4=="" || $4=="-")bad=1;count["deferred"]++}
    else if($1=="summary") {
      if(NF!=6 || summaries++ || $2!=count["selected"]+0 || $3!=count["deferred"]+0 || $4!=count["blocked"]+0 || $5!=uncovered+0 || $6!=count["exempt-with-record"]+0)bad=1
    } else bad=1
  }
  END {
    if(ids["plist-reader-sha256"]!=plist_needed+0 || ids["macho-reader-sha256"]!=macho_needed+0)bad=1
    split("os os-version kernel process-arch hardware-arch", runtime_fields, " ")
    for(i=1;i<=5;i++) {
      key="runtime-" runtime_fields[i]
      if(ids[key]!=1 || (values["tier"]=="runtime" ? values[key]=="-" : values[key]!="-"))bad=1
    }
    if(values["tier"]=="runtime" && (values["runtime-os"] !~ /^(Darwin|Linux)$/ || values["runtime-process-arch"] !~ /^(x86_64|arm64)$/ || values["runtime-hardware-arch"] !~ /^(x86_64|arm64)$/))bad=1
    for(s in statuses) {if(statuses[s]=="exempt-with-record") {if(!(s in records) || records[s]!=1)bad=1} else if(s in records)bad=1};for(s in records)if(!(s in statuses) || statuses[s]!="exempt-with-record")bad=1;if(!done || summaries!=1 || !ids["host"] || !ids["tier"] || !ids["source-snapshot-sha256"] || !ids["capabilities-sha256"] || !ids["ctest-json-sha256"] || !ids["ctest-executables-sha256"] || !ids["artifact-bindings-sha256"] || !ids["prepared-manifest-sha256"] || !ids["exemptions-sha256"] || !ids["source-context-sha256"] || !ids["policy-code-sha256"] || !ids["helper-tree-sha256"])bad=1;exit bad ? 2 : 0}
' "$w" || exit 2
finished=1
