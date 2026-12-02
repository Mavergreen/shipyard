# platform: host-agnostic
# spec: tests/policy-workflow-closure-test.sh -- reusable calls are typed model nodes, never YAML lines or executable hooks.
BEGIN {FS="\t"}
function decode(s) {gsub(/%09/,"\t",s);gsub(/%0A/,"\n",s);gsub(/%0D/,"\r",s);gsub(/%25/,"%",s);return s}
function encode(s) {gsub(/%/,"%25",s);gsub(/\t/,"%09",s);gsub(/\n/,"%0A",s);gsub(/\r/,"%0D",s);return s}
function fail(message) {print "workflow-closure: " source ":" line ": " message > "/dev/stderr";bad=1}
$2~/^\$\/jobs\/[^\/]+\/[^\/]+$/ {split($2,parts,"/");fields[parts[3],parts[4]]=1;field_line[parts[3],parts[4]]=$NF}
$1=="map" && $2=="$/jobs" {jobs_map=1}
$1=="map" && $2~/^\$\/jobs\/[^\/]+$/ {jobs++}
$1=="map" && $2=="$/on" {on_map=1}
$1=="scalar" && $2=="$/on/workflow_call" {if($3!="null")fail("workflow_call options must be a mapping or null");else callable=1}
$1=="map" && $2=="$/on/workflow_call" {callable=1}
$1=="scalar" && $2=="$/on" && $3=="string" && $4=="workflow_call" {callable=1}
$1=="scalar" && $2~/^\$\/on\/[0-9]+$/ && $3=="string" && $4=="workflow_call" {callable=1}
$2~/^\$\/jobs\/[^\/]+\/uses$/ {
 line=$NF
 if($1!="scalar" || $3!="string") {fail("reusable workflow call must be a string");next}
 split($2,p,"/");job=p[3];uses=decode($4);call_jobs[job]=1
 if(job!~/^[A-Za-z_][A-Za-z_0-9-]*$/) {fail("unsupported job identity");next}
 if(uses~/^[.]\/[.]github\/workflows\/[^\/]+[.](yml|yaml)$/)print "local\t" job "\t" encode(substr(uses,3)) "\t" line
 else if(uses~/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+\/[.]github\/workflows\/[^\/]+[.](yml|yaml)@[^[:space:]@]+$/)print "remote\t" job "\t" $4 "\t" line
 else fail("unsupported reusable workflow locator")
}
END {
 for(job in call_jobs)for(pair in fields) {split(pair,parts,SUBSEP);if(parts[1]!=job)continue;key=parts[2]
  if(key!~/^(name|uses|with|secrets|strategy|needs|if|concurrency|permissions|cache-mode)$/) {line=field_line[job,key];fail("unsupported field on reusable caller: " key)}
 }
 if(!jobs_map || !jobs)fail("workflow requires jobs");if(required_callable && !callable)fail("local callee does not declare workflow_call");exit bad?2:0}
