# platform: host-agnostic
# spec: tests/policy-consolidation-backlog-test.sh -- compare stable consolidation task states without guessing from prose.
BEGIN {OFS="\t"}
function id(s) {return s~/^[a-z][a-z0-9]*(-[a-z0-9]+)*$/}
function path(s) {
 return s~/^[A-Za-z0-9_.-]+(\/[A-Za-z0-9_.-]+)*$/ && s!~/(^|\/)\.\.?($|\/)/
}
FILENAME==ARGV[3] {
 if(!id($0) || wanted[$0]++)bad=1
 next
}
/^[[:space:]]*#/ || NF==0 {next}
{
 if(NF!=4 || !id($1) || $4!~/[^[:space:]]/ || $4~/[\001-\037\177]/ ||
    ($2!="open" && $2!="landed") || ($2=="open" ? $3!="-" : $3=="-" || !path($3)) ||
    seen[FILENAME,$1]++){bad=1;next}
 if(FILENAME==ARGV[1]) {
  previous[$1]=$2
  previous_evidence[$1]=$3
 } else {
  current[$1]=$2
  evidence[$1]=$3
 }
}
END {
 if(bad)exit 2
 for(task in previous) {
  if(!(task in current))print "fail",task,"published task is missing"
  else if(previous[task]=="landed" && current[task]!="landed")print "fail",task,"landed task was reopened"
 }
 for(task in wanted) {
  if(!(task in current))print "fail",task,"declared landing is absent from the backlog"
  else if(current[task]=="open")print "fail",task,"declared landing remains open"
 }
 for(task in current)if(current[task]=="landed" && (previous[task]!="landed" || previous_evidence[task]!=evidence[task] || wanted[task]))
  print "evidence",task,evidence[task]
}
