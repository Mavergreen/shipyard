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
{
 code=derive_trim($0)
 if(code=="" || code~/^#/)next
 if(FNR==writer) {
  if(!unknown && depth==0 && root_var!="." && location[root_var]=="checkout")bound=1
  exit
 }
 if(code~/^set -e(u)?$/)next
 if(code~/^([.]|source)[ \t]+/) {
  if(code==". \"$SELF/msc.sh\"")locator=1
  else if(code!=". \"$SHIPYARD_SCRIPTS/mavericks_fetch.sh\"")unknown=1
  next
 }
 if(code~/^(case|if|for|while|until)[ \t]/ && code!~/([ \t;])(esac|fi|done)$/)depth++
 if(code~/^(esac|fi|done)([ \t]+#.*)?$/)depth--
 if(code~/^[A-Za-z_][A-Za-z_0-9]*[ \t]*[(][)][ \t]*[{][ \t]*$/)depth++
 if(code=="{")depth++
 if(code=="}")depth--
 if(code~/^exit([ \t]|$)/ && depth==0)unknown=1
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
