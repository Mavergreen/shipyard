# spec: tests/policy-observation-tier-completion-test.sh -- complete adapter frames bind exactly the observations needed for each public-tier verdict.
function hash(value) {return length(value)==64 && value !~ /[^a-f0-9]/}
BEGIN {
 if (tier=="artifact") {
  split("artifact-release-plan-sha256 artifact-inventory-sha256 artifact-dist-sha256 artifact-conformance-sha256 artifact-compatibility-sha256", keys, " ")
  for (i in keys) required[keys[i]]="hash"
  required["artifact-subject-count"]="count"
  rules["producer-complete"]=1
  rules["artifact-coherent"]=1
  rules["compat-symbols"]=1
 } else if (tier=="runtime") {
  required["runtime-evidence-trust"]="trust"
  required["runtime-host"]="host"
  required["runtime-plan-sha256"]="hash"
  required["runtime-evidence-stream-sha256"]="hash"
  required["runtime-os-version"]="field"
  required["runtime-kernel"]="field"
  required["runtime-process-arch"]="arch"
  required["runtime-hardware-arch"]="arch"
  rules["target-suites"]=1
 } else bad=1
 if (status !~ /^(0|1|2)$/)bad=1
}
$1=="schema" || $1=="end" {next}
$1=="identity" {
 type=required[$2]
 if (!type || seen[$2]++)bad=1
 if ((type=="hash" && !hash($3)) ||
     (type=="count" && $3!~/^[1-9][0-9]*$/) ||
     (type=="trust" && $3!="caller-trusted-shared-runner") ||
     (type=="host" && $3!~/^Darwin\/(x86_64|arm64)$/) ||
     (type=="arch" && $3!~/^(x86_64|arm64)$/) ||
     (type=="field" && ($3=="" || $3=="-")))bad=1
 next
}
$1=="result" {
 if (!($2 in rules) || verdict[$2] || $3!~/^(pass|fail|blocked)$/ || $4!="dist")bad=1
 verdict[$2]=$3
 counts[$3]++
 next
}
{bad=1}
END {
 if (status==0) {
  for (key in required)if (seen[key]!=1)bad=1
  for (rule in rules)if (verdict[rule]!="pass")bad=1
 } else if (status==1) {
  if (counts["fail"]!=1 || counts["blocked"])bad=1
 } else if (status==2) {
  if (counts["blocked"]!=1 || counts["fail"])bad=1
 }
 if (verdict["artifact-coherent"] ~ /^(pass|fail)$/ && verdict["producer-complete"]!="pass")bad=1
 if (verdict["compat-symbols"] && verdict["artifact-coherent"]!="pass")bad=1
 exit bad ? 2 : 0
}
