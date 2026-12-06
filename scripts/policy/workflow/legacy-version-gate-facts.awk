# platform: host-agnostic
# spec: tests/check-family-conventions-9-test.sh -- use typed workflow nodes and preserve the historical shell-text checks.
function legacy_version_live_run(text, lines,n,i,body,seen) {
 gsub(/\r\n?/,"\n",text);sub(/\n$/,"",text)
 n=split(text,lines,"\n")
 for(i=1;i<=n;i++)if(lines[i]!~/^[[:space:]]*#/) {
  body=body (seen?"\n":"") lines[i];seen=1
 }
 return body
}
function legacy_version_calls(line,program, from,at,start,operands,mode) {
 from=1
 while((at=index(substr(line,from),program))) {
  start=from+at-1;from=start+length(program)
  if(program=="release-version.sh" && start>1 && substr(line,start-1,1)~/[-[:alnum:]_]/)continue
  operands=substr(line,from)
  if(match(operands,/&&|\|\||[;|]/))operands=substr(operands,1,RSTART-1)
  mode=(operands~/(^|[[:space:]])--mode([[:space:]]|=|$)/)
  if(program=="release-version.sh" && mode)derived_mode=1
  if(program=="check-release-version.sh" && !mode && operands~/(^|[[:space:]])--version([[:space:]]|=|$)/)unchecked_mode=1
 }
}
# spec: tests/check-family-conventions-9-test.sh -- literal false disables a version check independently of the order of workflow fields.
function legacy_version_disabled(value) {
 return value~/^[[:space:]]*(false|[$][{][{][[:space:]]*false[[:space:]]*[}][}])[[:space:]]*$/
}
function legacy_version_runner_node(kind,node,type,value,base, relative) {
 relative="$" substr(node,length(base)+1)
 json_emit(kind,relative,type,value,0)
 return json_expression_paths["$"]
}
BEGIN {
 runner_path="$/jobs/version-check/runs-on"
 matrix_path="$/jobs/version-check/strategy/matrix"
}
$1~/^(map|list|scalar)$/ {
 node=decode($2)
 if(node!~/^[$]\/jobs\/[A-Za-z_][A-Za-z_0-9-]*(\/|$)/)next
 depth=split(node,path_part,"/");job=path_part[3]
 step=(path_part[4]=="steps" && path_part[5]~/^[0-9]+$/)
 if(entry && job=="version-check") {
  if(node==runner_path || index(node,runner_path "/")==1)
   legacy_runner=legacy_version_runner_node($1,node,$3,decode($4),runner_path)
  if(node==matrix_path || index(node,matrix_path "/")==1)
   legacy_matrix=legacy_version_runner_node($1,node,$3,decode($4),matrix_path)
  if($1=="map" && step && depth==5)version_steps[++step_count]=path_part[5]
  if($1=="scalar" && ($3=="boolean" || $3=="string") && legacy_version_disabled(decode($4))) {
   if(depth==4 && path_part[4]=="if")version_job_disabled=1
   if(step && depth==6 && path_part[6]=="if")version_step_disabled[path_part[5]]=1
  }
 }
 if($1!="scalar" || $3!="string" || !step || depth!=6)next
 if(path_part[6]=="uses" && index($4,"action-gh-release"))manual[job]=1
 if(path_part[6]!="run")next
 body=legacy_version_live_run(decode($4))
 if(body~/(^|[[:space:];&|(])gh[[:space:]]+release[[:space:]]+(create|upload)([^[:alnum:]_]|$)/)manual[job]=1
 if(entry && job=="version-check")run_text[path_part[5]]=body
}
END {
 for(job in manual)print "direct-publisher\t" job
 if(!entry)exit
 runner_labels=(legacy_runner?json(legacy_runner,0):"\"\"")
 if(index(runner_labels,"matrix"))runner_labels=runner_labels (legacy_matrix?json(legacy_matrix,0):"\"\"")
 gsub(/[[:space:]]/,"",runner_labels)
 print "version-runner\t" runner_labels
 program=""
 for(i=1;i<=step_count;i++) {
  step_id=version_steps[i]
  if(version_job_disabled || version_step_disabled[step_id])continue
  body=run_text[step_id]
  if(index(body,"check-release-version.sh") && index(body,"--publishing"))has_publish_text=1
  program=program (i==1?"":"\n") body
 }
 if(!has_publish_text)print "version-finding\tnopublishing"
 gsub(/\\\n/," ",program)
 n=split(program,lines,"\n")
 for(i=1;i<=n;i++) {
  legacy_version_calls(lines[i],"release-version.sh")
  legacy_version_calls(lines[i],"check-release-version.sh")
 }
 if(derived_mode && unchecked_mode)print "version-finding\tnomode"
}
