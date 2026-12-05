# platform: host-agnostic
# spec: tests/policy-toolchain-pins-test.sh -- bind actual compiler fetch arguments and closed pin substitutions to their install operands.
BEGIN {FS="\t";single=sprintf("%c",39)}
function decode_pin_arg(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function pin_argument(state,product,file,reason) {
 print "pin\t" state "\t" subject "\t" product "\t" file "\t" reason
}
function same_source_install(head, tool) {
 return (installed && !scripts_override && (head=="$SHIPYARD_SCRIPTS/" tool || head=="${SHIPYARD_SCRIPTS}/" tool)) ||
        (self && (head=="scripts/" tool || head=="./scripts/" tool))
}
function pin_substitution(parent,position, frame) {
 frame=child[parent,position]
 if(!frame)return ""
 if(program_name[frame]=="pin" && arguments[frame]==1 &&
    argument[frame,1]~/^[A-Za-z0-9_-]+$/ && function_count==1 && closed_function && function_line<line[parent])
  return "components/" argument[frame,1] "/version"
 if(program_name[frame]=="tr" && arguments[frame]==2 && argument[frame,1]=="-d" && argument[frame,2]=="[:space:]" &&
    reads[frame]==1 && input_path[frame]~/^components\/[A-Za-z0-9_-]+\/version$/)
  return input_path[frame]
 return ""
}
function scan_invocation(frame,head,base,first,i,expected,operand,fields,product,actual,tool) {
 head=program_name[frame];first=1
 if(head~/^(sh|\/bin\/sh|bash|\/bin\/bash)$/) {
  while(first<=arguments[frame] && argument[frame,first]~/^(-e|-u|-eu|--)$/)first++
  head=argument[frame,first++]
 }
 tool=head;sub(/.*\//,"",tool)
 if(tool=="fetch_clang22.sh") {
  expected=pin_product_path("clang22")
  if(!same_source_install(head,tool) || !root_source || arguments[frame]!=first || dynamic[frame,first])
   pin_argument("blocked","clang22",expected,"the compiler pin directory or same-checkout fetch helper cannot be verified")
  else if(argument[frame,first]!~/^(\.\/)?components\/clang22\/?$/)
   pin_argument("fail","clang22",expected,"the compiler fetch uses a different pin directory")
  else pin_argument("check","clang22",expected,"-")
  return
 }
 if(tool!="install-products.sh")return
 for(i=first;i<=arguments[frame];i++) {
  split(argument[frame,i],fields,"@");product=fields[1];expected=pin_product_path(product)
  if(!length(expected))continue
  operand=substr(argument[frame,i],length(product)+2)
  if(!dynamic[frame,i])pin_argument("fail",product,expected,"the shell installer takes a literal toolchain release; use a tracked pin file")
  else if(!same_source_install(head,tool) || !root_source || operand!="$()" || (actual=pin_substitution(frame,i))=="")
   pin_argument("blocked",product,expected,"the shell installer cannot be traced to the same-checkout toolchain pin reader")
  else if(actual!=expected)pin_argument("fail",product,expected,"the shell installer reads a different pin file")
  else pin_argument("check",product,expected,"-")
 }
}
FILENAME==program_file {
 text=$0;sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text)
 if(text=="pin() { tr -d " single "[:space:]" single " < \"components/$1/version\"; }")closed_function++
 next
}
$1=="start" && NF==4 {
 frame=$2;line[frame]=$3;program_name[frame]=decode_pin_arg($4);active[++depth]=frame
 invocation[++count]=frame
 next
}
$1=="end" && NF==2 && $2==active[depth] {
 frame=active[depth--]
 if(depth)last_child[active[depth]]=frame
 next
}
$1=="arg" && NF==4 && $2==active[depth] {
 frame=$2;position=++arguments[frame];argument[frame,position]=decode_pin_arg($3);dynamic[frame,position]=$4
 if(argument[frame,position]~/[$]\(\)/ && (frame in last_child))child[frame,position]=last_child[frame]
 delete last_child[frame]
 next
}
$1=="read" && NF==4 && $2==active[depth] {reads[$2]++;input_path[$2]=decode_pin_arg($3);next}
$1=="definition" && NF==3 {if($3=="pin"){function_count++;function_line=$2};next}
$1=="assignment" && NF==4 {if($3~/^SHIPYARD_SCRIPTS=/)scripts_override=1;next}
$1~/^(case|case-end|pattern)$/ {next}
{invalid=1}
END {
 if(invalid || depth)exit 2
 for(i=1;i<=count;i++)scan_invocation(invocation[i])
}
