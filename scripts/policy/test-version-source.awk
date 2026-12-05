# platform: host-agnostic
# spec: tests/policy-test-version-not-literal-test.sh -- bind the observed product version and its assertion operands to the tracked root input.
BEGIN {FS=OFS="\t"}
function test_version_decode(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function variable(text) {gsub(/[$}{]/,"",text);return text}
function plain_variable(text) {return text~/^[$]([A-Za-z_][A-Za-z0-9_]*|[{][A-Za-z_][A-Za-z0-9_]*[}])$/}
function pin_path(text) {
 return text~/^[$](ROOT|REPO_ROOT|MAVERICKS_ROOT|[{](ROOT|REPO_ROOT|MAVERICKS_ROOT)[}])\/UPSTREAM_VERSION$/ ||
        text~/^([.]\/)?UPSTREAM_VERSION$/
}
function semver_word(text) {return text~/(^|[^A-Za-z0-9.])v?[0-9]+[.][0-9]+([.][0-9A-Za-z]+)?([^A-Za-z0-9.]|$)/}
function product_binary(text, leaf) {
 if(plain_variable(text))text=binary_value[variable(text)]
 leaf=text;sub(/.*\//,"",leaf)
 if(!(leaf in product))return 0
 return text==leaf || text~/^[$](STAGE|OUT|PREFIX|BUILT|ROOT|REPO_ROOT|[{](STAGE|OUT|PREFIX|BUILT|ROOT|REPO_ROOT)[}])\/([^\/]+\/)*bin\/[A-Za-z0-9_.-]+$/ ||
        text~/^\/usr\/local\/mavergreen\/[A-Za-z0-9_.-]+\/bin\/[A-Za-z0-9_.-]+$/
}
function assign_text(text, dynamic, n,key,content) {
 n=index(text,"=");key=substr(text,1,n-1);content=substr(text,n+1)
 delete variable_role[key];delete binary_value[key]
 if(pin_path(content))variable_role[key]="pin-path"
 else if(product_binary(content))binary_value[key]=content
 else if(dynamic && plain_variable(content)) {
  variable_role[key]=variable_role[variable(content)]
  binary_value[key]=binary_value[variable(content)]
 } else if(!dynamic && semver_word(content))variable_role[key]="literal"
}
function operand(text, dynamic, name, literal) {
 if(!dynamic)return semver_word(text)?"literal":""
 if(!match(text,/[$]([A-Za-z_][A-Za-z0-9_]*|[{][A-Za-z_][A-Za-z0-9_]*[}])/))return "unknown"
 name=variable(substr(text,RSTART,RLENGTH))
 literal=substr(text,1,RSTART-1) substr(text,RSTART+RLENGTH)
 if(semver_word(literal))return "literal"
 if(literal~/[$]/)return "unknown"
 if(variable_role[name]=="pin" || variable_role[name]=="literal" || variable_role[name]=="actual")return variable_role[name]
 return "unknown"
}
function report(role,line) {print role,line}
function expected(role,line) {
 if(role=="pin")report("pass",line)
 else if(role=="literal")report("fail",line)
 else report("blocked",line)
}
function assertion(frame, left,right,middle) {
 if(arg_count[frame]!=(command_name[frame]=="["?4:3))return
 middle=arguments[frame,2]
 if(middle!="=" && middle!="==")return
 left=operand(arguments[frame,1],expanded[frame,1])
 right=operand(arguments[frame,3],expanded[frame,3])
 if(children[frame]==1 && child_role[frame]=="actual") {
  if(arguments[frame,1]=="$()")left="actual"
  if(arguments[frame,3]=="$()")right="actual"
 }
 if(left=="actual")expected(right,lines[frame])
 else if(right=="actual")expected(left,lines[frame])
}
function stage_role(frame, name,i,assignment,value,seed,role) {
 name=command_name[frame]
 if(index(name,"@assign:")==1) {
  assignment=substr(name,9)
  if(arg_count[frame]==1 && arguments[frame,1]=="$()" && all_children[frame]) {
   seed=child_role[frame]
   if(children[frame]>1 && !(seed=="actual" && terminal_filter[frame] && children[frame]==2))seed=""
   delete binary_value[assignment];variable_role[assignment]=seed
  } else {delete binary_value[assignment];delete variable_role[assignment]}
  return ""
 }
 if(name=="[" || name=="test") {assertion(frame);return ""}
 if(name=="." || name=="source") {
  value=arguments[frame,1]
  if(arg_count[frame]!=1)return ""
  if(mode=="test" && value~/^(\$[{]?(ROOT|REPO_ROOT|MAVERICKS_ROOT)[}]?\/|[.]\/)?build\/versions[.]sh$/)
   for(assignment in offered_pin)variable_role[assignment]="pin"
  else if(mode=="helper" && value~/^(\$[{]?(ROOT|REPO_ROOT|MAVERICKS_ROOT)[}]?\/|[.]\/)?build\/lib[.]sh$/ && library_source)
   shared_reader=1
  else if(mode=="library") {
   if(value~/^[$](MAVERICKS_ROOT|REPO_ROOT|[{](MAVERICKS_ROOT|REPO_ROOT)[}])\/build\/msc[.]sh$/)
    loaded_locator=1
   else if(loaded_locator && value~/^[$](SHIPYARD|SHIPYARD_SCRIPTS|[{](SHIPYARD|SHIPYARD_SCRIPTS)[}])\/lib[.]sh$/)
    shared_reader=1
   else shared_reader=0
  }
  return ""
 }
 if(name=="export") {
  for(i=1;i<=arg_count[frame];i++)if(arguments[frame,i]~/^[A-Za-z_][A-Za-z0-9_]*=/)
   assign_text(arguments[frame,i],expanded[frame,i])
  return ""
 }
 if(name=="unset") {
  for(i=1;i<=arg_count[frame];i++){delete variable_role[arguments[frame,i]];delete binary_value[arguments[frame,i]]}
  return ""
 }
 if(name=="eval") {delete_pending=1;shared_reader=0;return ""}
 if(product_binary(name) && arg_count[frame]==1 && arguments[frame,1]=="--version")return "actual"
 if(!(name in local_function) && ((name=="cat" && ((arg_count[frame]==1 && pin_path(arguments[frame,1])) ||
                     (arg_count[frame]==0 && pin_path(read_path[frame]) && !read_ambiguous[frame]))) ||
    (name=="tr" && arg_count[frame]==2 && arguments[frame,1]=="-d" && pin_path(read_path[frame]) && !read_ambiguous[frame]) ||
    (name=="upstream_version" && shared_reader && variable_role["MAVERICKS_UPSTREAM_FILE"]=="pin-path" && !arg_count[frame])))
  return "pin"
 if(name=="printf" && arg_count[frame]==2 && arguments[frame,1]=="%s\\n" &&
    operand(arguments[frame,2],expanded[frame,2])=="actual")return "actual"
 if((name=="sed" && arg_count[frame]==2 && arguments[frame,1]=="-n" && arguments[frame,2]=="1p") ||
    (name=="head" && arg_count[frame]==2 && arguments[frame,1]=="-n" && arguments[frame,2]=="1"))return "first-line"
 return ""
}
FILENAME==ARGV[1] {
 if($1~/^[A-Za-z0-9_.-]+$/)product[$1]=1
 next
}
FILENAME==ARGV[2] {
 if($1=="pin" && $2~/^[A-Za-z_][A-Za-z0-9_]*$/)offered_pin[$2]=1
 if($1=="shared-reader")library_source=1
 next
}
$1=="definition" && NF==3 && $3~/^[A-Za-z_][A-Za-z0-9_]*$/ {
 local_function[$3]=1
 if($3=="upstream_version")shared_reader=0
 next
}
$1=="assignment" && NF==4 && $4~/^[01]$/ {if(!depth)assign_text(test_version_decode($3),$4);next}
$1=="case" && NF==5 && $5~/^[01]$/ {
 if(operand(test_version_decode($4),$5)=="actual")selected_case[$2]=$3
 next
}
$1=="pattern" && NF==5 && $5~/^[01]$/ {
 if($2 in selected_case) {
  role=operand(test_version_decode($4),$5)
  if(role=="literal")case_verdict[$2]="fail"
  else if(role=="unknown" && case_verdict[$2]!="fail")case_verdict[$2]="blocked"
  else if(role=="pin" && case_verdict[$2]=="")case_verdict[$2]="pass"
 }
 next
}
$1=="case-end" && NF==2 {
 if($2 in selected_case && case_verdict[$2]!="")report(case_verdict[$2],selected_case[$2])
 delete selected_case[$2];delete case_verdict[$2];next
}
$1=="start" && NF==4 && $2~/^[0-9]+$/ && $3~/^[0-9]+$/ {
 if($2 in command_name)invalid=1
 command_name[$2]=test_version_decode($4);lines[$2]=$3;stack[++depth]=$2;all_children[$2]=1
 next
}
$1=="arg" && NF==4 && $2==stack[depth] && $4~/^[01]$/ {
 ix=++arg_count[$2];arguments[$2,ix]=test_version_decode($3);expanded[$2,ix]=$4;next
}
$1=="read" && NF==4 && $2==stack[depth] && $4~/^[01]$/ {
 if($2 in read_path)read_ambiguous[$2]=1
 read_path[$2]=test_version_decode($3);next
}
$1=="end" && NF==2 && $2==stack[depth] {
 frame=stack[depth];delete stack[depth];depth--
 role=stage_role(frame)
 if(depth) {
  ancestor=stack[depth];children[ancestor]++
  if(role=="first-line")terminal_filter[ancestor]=1
  else if(role!="" && children[ancestor]==1)child_role[ancestor]=role
  else all_children[ancestor]=0
 }
 if(delete_pending) {
  for(ix in variable_role)delete variable_role[ix]
  for(ix in binary_value)delete binary_value[ix]
  delete_pending=0
 }
 for(ix=1;ix<=arg_count[frame];ix++) {delete arguments[frame,ix];delete expanded[frame,ix]}
 delete arg_count[frame];delete command_name[frame];delete lines[frame];delete read_path[frame];delete read_ambiguous[frame]
 delete children[frame];delete child_role[frame];delete all_children[frame];delete terminal_filter[frame]
 next
}
{invalid=1}
END {
 if(depth)invalid=1
 for(frame in selected_case)invalid=1
 if(invalid)exit 2
 if(mode=="helper")for(name in variable_role)if(variable_role[name]=="pin")print "pin",name
 if(mode=="library" && shared_reader)print "shared-reader"
}
