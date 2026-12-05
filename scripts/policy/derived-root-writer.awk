# platform: host-agnostic
# spec: tests/policy-derived-upstream-test.sh -- bind the observed output to the hook checkout independently of ambient cwd.
function derive_trim(text) {sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text);return text}
function derive_dir(text) {
 if(text~/^".*"$/)text=substr(text,2,length(text)-2)
 sub(/^[$][(]CDPATH=([\047][\047]|["]["])?[ \t]+/,"$( ",text)
 sub(/^[$][(] cd/,"$(cd",text)
 sub(/[ \t]+-P[)]$/,")",text)
 if(text=="$(cd \"$(dirname \"$0\")\" && pwd)")return "source-directory"
 if(text=="$(cd \"$(dirname \"$0\")/..\" && pwd)")return "checkout"
 if((text=="$(cd \"$SELF/..\" && pwd)" && location["SELF"]=="source-directory") ||
    (text=="$(cd \"$HERE/..\" && pwd)" && location["HERE"]=="source-directory"))return "checkout"
 return ""
}
# spec: tests/policy-derived-upstream-test.sh -- a root writer may use a closed local printf-to-sed value function.
function derived_stdout(code) {
 return code~/^printf '%s\\n' "[$]1" [|] sed( -e '[^']+')+$/
}
{
 code=derive_trim($0)
 if(code=="" || code~/^#/)next
 if(FNR==writer) {
  if(!unknown && depth==0 && local_function=="" && !print_only && root_var!="." &&
     location[root_var]=="checkout" && (writer_function=="" || safe_output[writer_function]==1))bound=1
  exit
 }
 if(writer_function!="" && !unknown && location[root_var]=="") {
  if(local_function!="") {
   if(code=="}") {
    if(local_function==writer_function && function_lines==1 && function_output) safe_output[local_function]++
    local_function=""
   } else {
    function_lines++
    if(derived_stdout(code))function_output=1
   }
   next
  }
  if(print_only) {
   if(code=="fi")print_only=0
   else if(code~/^(else|elif|if)([ \t]|$)/)unknown=1
   next
  }
  if(depth==0 && code~/^[A-Za-z_][A-Za-z_0-9]*[(][)][ \t]*[{]$/) {
   local_function=substr(code,1,index(code,"(")-1)
   if(function_names[local_function]++)unknown=1
   function_lines=function_output=0
   next
  }
  if(depth==0 && code=="if [ \"${1:-}\" = \"--print\" ]; then"){print_only=1;next}
 }
 if(code~/^set -e(u)?$/)next
 if(code~/^([.]|source)[ \t]+/) {
  if(code==". \"$SELF/msc.sh\"")locator=1
  else if(code!=". \"$SHIPYARD_SCRIPTS/mavericks_fetch.sh\"")unknown=1
  next
 }
 if(code~/^(case|if|for|while|until)[ \t]/ && code!~/([ \t;])(esac|fi|done)$/)depth++
 if(code~/^(esac|fi|done)([ \t]+#.*)?$/)depth--
 if(code~/^[A-Za-z_][A-Za-z_0-9]*[ \t]*[(][)][ \t]*[{][ \t]*$/) {
  depth++
  if(writer_function!="")unknown=1
 }
 if(code=="{" || code~/ (\|\||&&) [{]$/)depth++
 if(code~/^exit([ \t]|$)/ && depth==0)unknown=1
 if(code=="}" || code~/^exit [0-9]+;[ \t]*[}]$/)depth--
 assignment=code;sub(/^export[ \t]+/,"",assignment)
 if(assignment~/^[A-Za-z_][A-Za-z_0-9]*=/) {
  name=substr(assignment,1,index(assignment,"=")-1)
  if(name!="SELF" && name!="HERE" && name!=root_var)next
  sub(/;[ \t]+export[ \t]+[A-Za-z_][A-Za-z_0-9]*$/,"",assignment)
  if(depth || unknown)location[name]=""
  else location[name]=derive_dir(substr(assignment,index(assignment,"=")+1))
 } else if(location[root_var]!="checkout" && code!~/^(case|if|for|while|until)[ \t]/)unknown=1
}
END {
 if(bound && locator)print "locator"
 exit bound?0:1
}
