# platform: host-agnostic
# spec: tests/policy-workflow-expressions-test.sh -- evaluate typed workflow expressions without executing producer or product code.
BEGIN {FS="\t";for(byte=1;byte<=255;byte++)ordinal[sprintf("%c",byte)]=byte}
function fail(message) {failed=1;print "workflow-expression: " message > "/dev/stderr";exit 2}
function decode(s) {gsub(/%09/,"\t",s);gsub(/%0A/,"\n",s);gsub(/%0D/,"\r",s);gsub(/%25/,"%",s);return s}
function enc(s) {gsub(/%/,"%25",s);gsub(/\t/,"%09",s);gsub(/\n/,"%0A",s);gsub(/\r/,"%0D",s);return s}
function pointer_decode(s) {gsub(/~1/,"/",s);gsub(/~0/,"~",s);return s}
function make(t,v, id) {id=++serial;types[id]=t;values[id]=v;return id}
function put(object,key,value,canonical) {
 canonical=fold(key)
 if(!((object SUBSEP canonical) in members))order[object,sizes[object]++]=canonical
 members[object,canonical]=value;labels[object,canonical]=key
}
function require_available(id) {if(unavailable[id]!="")fail(unavailable[id]);return id}
function required_member(object,key,type, id) {
 if(!((object SUBSEP fold(key)) in members))fail("missing scenario fact " key)
 id=members[object,fold(key)];if(types[id]!=type)fail("invalid scenario fact type " key);return id
}
function has_symbol(id, i,key) {
 require_available(id)
 if(symbolic[id])return 1
 if(types[id]~/^(map|list|projection)$/)for(i=0;i<sizes[id];i++) {key=(types[id]=="projection"?i:order[id,i]);if(has_symbol(members[id,key]))return 1}
 return 0
}
function truth(id) {require_available(id);return !(types[id]=="null" || (types[id]=="boolean" && values[id]=="false") || (types[id]=="number" && values[id]+0==0) || (types[id]=="string" && values[id]==""))}
function string(id) {
 require_available(id)
 if(types[id]=="null")return ""
 if(types[id]~/^(map|list|projection)$/)fail("object/array cannot be implicitly converted to a string")
 if(types[id]=="number")return sprintf("%.15g",values[id]+0)
 return values[id]
}
function fold(s) {if(s ~ /[\200-\377]/)fail("non-ASCII case comparison requires a registered adapter");return tolower(s)}
function numeric(id, s,base,i,d,n) {
 require_available(id)
 if(has_symbol(id))fail("identity-dependent numeric conversion is unsupported")
 if(types[id]=="null")return 0
 if(types[id]=="boolean")return values[id]=="true"?1:0
 if(types[id]=="number")return values[id]+0
 if(types[id]!="string") {nan=1;return 0}
 s=values[id];sub(/^[ \t\r\n]+/,"",s);sub(/[ \t\r\n]+$/,"",s);if(s=="")return 0
 if(s ~ /^0x[0-9a-fA-F]+$/ || s ~ /^0o[0-7]+$/) {
  base=(substr(s,2,1)=="x"?16:8);n=0
  for(i=3;i<=length(s);i++) {d=index("0123456789abcdef",tolower(substr(s,i,1)))-1;n=n*base+d;if(n>4294967295) {nan=1;return 0}}
  return n>=2147483648?n-4294967296:n
 }
 if(s!~/^[+-]?(([0-9]+([.][0-9]*)?)|([.][0-9]+))([eE][+-]?[0-9]+)?$/) {nan=1;return 0}
 return s+0
}
function equal(a,b, x,y) {
 require_available(a);require_available(b)
 if(has_symbol(a) || has_symbol(b))fail("identity-dependent comparison is unsupported")
 if(types[a]==types[b]) {
  if(types[a]~/^(map|list|projection)$/)return a==b
  if(types[a]=="string")return fold(values[a])==fold(values[b])
  if(types[a]=="number")return values[a]+0==values[b]+0
  return values[a]==values[b]
 }
 nan=0;x=numeric(a);y=numeric(b);return !nan && x==y
}
function boolean(value) {return make("boolean",value?"true":"false")}
function lookup(id,key, out,i,child,n) {
 require_available(id)
 if(inspection) {out=make("string","");if(reference_path[id]!="")reference_path[out]=reference_path[id] "/" (key==""?"*":fold(key));return out}
 if(types[id]=="projection") {
  out=make("projection","");n=0
  for(i=0;i<sizes[id];i++) {
   child=members[id,i]
   if(types[child]=="map" || types[child]=="list")if((child SUBSEP fold(key)) in members)members[out,n++]=members[child,fold(key)]
  }
  sizes[out]=n;return out
 }
 if(types[id]!~/^(map|list)$/)fail("property access requires a supplied object")
 if((id SUBSEP fold(key)) in members)return members[id,fold(key)]
 return make("string","")
}
function project(id, out,i) {
 require_available(id)
 if(inspection) {out=make("string","");if(reference_path[id]!="")reference_path[out]=reference_path[id] "/*";return out}
 if(types[id]!~/^(map|list|projection)$/)fail("wildcard projection requires an object/array")
 out=make("projection","")
 for(i=0;i<sizes[id];i++)members[out,i]=members[id,types[id]=="projection"?i:order[id,i]]
 sizes[out]=sizes[id];return out
}
function quote_json(s, out,i,c,n) {
 out="\"";for(i=1;i<=length(s);i++) {c=substr(s,i,1);n=ordinal[c];if(c=="\"" || c=="\\")out=out "\\" c;else if(c=="\n")out=out "\\n";else if(c=="\r")out=out "\\r";else if(c=="\t")out=out "\\t";else if(n<32)fail("unsupported JSON control");else out=out c};return out "\""
}
function json(id, depth,out,i,key,indent,childindent) {
 require_available(id)
 if(types[id]=="string")return quote_json(values[id])
 if(types[id] ~ /^(number|boolean|null)$/)return values[id]
 indent="";for(i=0;i<depth;i++)indent=indent "  ";childindent=indent "  "
 out=(types[id]=="map"?"{":"[")
 for(i=0;i<sizes[id];i++) {key=(types[id]=="projection"?i:order[id,i]);if(i)out=out ",";out=out "\n" childindent;if(types[id]=="map")out=out quote_json(labels[id,key]) ": ";out=out json(members[id,key],depth+1)}
 if(sizes[id])out=out "\n" indent
 return out (types[id]=="map"?"}":"]")
}
function json_emit(kind,path,type,value,line, id,parent,key,pid) {
 id=make(kind=="scalar"?type:kind,kind=="scalar"?value:"");json_expression_paths[path]=id
 if(path=="$")json_expression_result=id
 else {
  parent=path;sub(/\/[^\/]*$/,"",parent);key=pointer_decode(substr(path,length(parent)+2));pid=json_expression_paths[parent]
  if((pid SUBSEP fold(key)) in members)fail("case-insensitive JSON key collision")
  put(pid,key,id)
 }
}
function evaluate_expression(text, result) {
 expression=text;expression_operations=0;expression_calls=0
 sub(/^[ \r\n\t]+/,"",expression);sub(/[ \r\n\t]+$/,"",expression)
 if(substr(expression,1,3)=="${{") {if(substr(expression,length(expression)-1)!="}}")fail("unclosed condition");expression=substr(expression,4,length(expression)-5)}
 position=1;has_status=0;token();result=logical_or(0);if(lexeme!="end")fail("trailing condition tokens")
 return result
}
function template_end(text, j,c,quoted) {
 for(j=1;j<=length(text);j++) {
  c=substr(text,j,1)
  if(c=="\047") {if(quoted && substr(text,j+1,1)=="\047") {j++;continue};quoted=!quoted}
  if(!quoted && substr(text,j,2)=="}}")return j
 }
 fail("unclosed expression template")
}
function render_template(text, out,start,j,part,value,dependent,id) {
 out=""
 while((start=index(text,"${{"))>0) {
  out=out substr(text,1,start-1);text=substr(text,start+3);j=template_end(text)
  part=substr(text,1,j-1);value=evaluate_expression(part)
  out=out string(value);if(has_symbol(value))dependent=1
  text=substr(text,j+2)
 }
 id=make("string",out text);symbolic[id]=dependent;return id
}
function template_value(text,part,end) {
 if(substr(text,1,3)=="${{") {
  part=substr(text,4);end=template_end(part)
  if(end+1==length(part))return evaluate_expression(substr(part,1,end-1))
 }
 return render_template(text)
}
function token( c,start,n,s) {
 while(position<=length(expression) && substr(expression,position,1) ~ /[ \r\n\t]/)position++
 c=substr(expression,position,1);lexeme="";lexvalue=""
 if(c=="") {lexeme="end";return}
 if(c=="\047") {
  position++;s=""
  while(position<=length(expression)) {c=substr(expression,position++,1);if(c=="\047") {if(substr(expression,position,1)=="\047") {s=s c;position++;continue};lexeme="literal";lexvalue=make("string",s);return};s=s c}
  fail("unterminated single-quoted string")
 }
 if(match(substr(expression,position),/^-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?/)) {
  n=RLENGTH;s=substr(expression,position,n);position+=n;lexeme="literal";lexvalue=make("number",s);return
 }
 if(match(substr(expression,position),/^[A-Za-z_][A-Za-z_0-9-]*/)) {
  n=RLENGTH;s=substr(expression,position,n);position+=n
  if(s=="true" || s=="false") {lexeme="literal";lexvalue=make("boolean",s)}else if(s=="null") {lexeme="literal";lexvalue=make("null","null")}else {lexeme="identifier";lexvalue=s};return
 }
 s=substr(expression,position,2)
 if(s ~ /^(==|!=|&&|\|\||<=|>=)$/) {lexeme=s;position+=2;return}
 if(c ~ /^[!().,\[\]*<>]$/) {lexeme=c;position++;return}
 fail("unsupported expression token at byte " position)
}
function require(want) {if(lexeme!=want)fail("expected " want ", found " lexeme);token()}
function primary(depth, id,name,key,call_id,count,key_literal,key_operations,key_calls) {
 if(depth>128)fail("expression nesting exceeds limit")
 if(lexeme=="literal") {id=lexvalue;token()}
 else if(lexeme=="(") {token();id=logical_or(depth+1);require(")")}
 else if(lexeme=="identifier") {
  name=lexvalue;token()
  if(lexeme=="(") {
   token();call_id=++calls;count=0
   if(lexeme!=")")while(1) {args[call_id,count++]=logical_or(depth+1);if(lexeme!=",")break;token()}
   require(")");id=invoke(name,call_id,count)
  } else {
   if(inspection) {
    if(fold(name)!~/^(github|env|inputs|vars|needs|strategy|matrix|steps|job|jobs|runner|secrets)$/)fail("unsupported expression context: " name)
    id=make("string","");reference_path[id]=fold(name)
   } else {
    if(!(root SUBSEP fold(name) in members))fail("context producer is unavailable: " name)
    id=members[root,fold(name)]
   }
  }
 } else fail("expected expression value")
 while(lexeme=="." || lexeme=="[") {
  if(lexeme==".") {token();if(lexeme=="*") {id=project(id);token();continue};if(lexeme!="identifier")fail("expected property name");key=lexvalue;token()}
  else {
   token();if(lexeme=="*") {id=project(id);token();require("]");continue}
   key_literal=(lexeme=="literal" && types[lexvalue]=="string");key_operations=expression_operations;key_calls=expression_calls
   key=string(logical_or(depth+1))
   if(!key_literal || expression_operations!=key_operations || expression_calls!=key_calls)computed_reference=1
   require("]")
  }
  id=lookup(id,key)
 }
 if(inspection && reference_path[id]!="") {if(!(reference_path[id] in references))reference_order[reference_count++]=reference_path[id];references[reference_path[id]]=1}
 return id
}
function unary(depth, id) {if(lexeme=="!") {expression_operations++;token();id=unary(depth+1);return boolean(!truth(id))};return primary(depth+1)}
function relational(depth, a,b,op,x,y,result) {
 a=unary(depth+1)
 while(lexeme ~ /^(<|>|<=|>=)$/) {
  expression_operations++;op=lexeme;token();b=unary(depth+1)
  if(has_symbol(a) || has_symbol(b))fail("identity-dependent comparison is unsupported")
  if(types[a]=="string" && types[b]=="string") {x=fold(values[a]);y=fold(values[b]);nan=0}
  else {nan=0;x=numeric(a);y=numeric(b)}
  result=!nan && (op=="<"?x<y:op==">"?x>y:op=="<="?x<=y:x>=y);a=boolean(result)
 }
 return a
}
function equality(depth, a,b,op) {a=relational(depth+1);while(lexeme=="==" || lexeme=="!=") {expression_operations++;op=lexeme;token();b=relational(depth+1);a=boolean(op=="=="?equal(a,b):!equal(a,b))};return a}
function logical_and(depth, a,b,prior,take) {
 a=equality(depth+1)
 while(lexeme=="&&") {
  expression_operations++;token();prior=inspection;take=truth(a)
  if(!prior && !take)inspection=1
  b=equality(depth+1);inspection=prior
  if(take)a=b
 }
 return a
}
function logical_or(depth, a,b,prior,take) {
 a=logical_and(depth+1)
 while(lexeme=="||") {
  expression_operations++;token();prior=inspection;take=!truth(a)
  if(!prior && !take)inspection=1
  b=logical_and(depth+1);inspection=prior
  if(take)a=b
 }
 return a
}
function invoke(name,call_id,count, a,b,s,out,i,c,j,key,id,result,identity_dependent) {
 expression_calls++;name=tolower(name);a=args[call_id,0];b=args[call_id,1]
 if(inspection) {
  if(name ~ /^(always|success|failure|cancelled)$/ && count==0) {has_status=1;return make("string","")}
  if(name ~ /^(startswith|endswith|contains)$/ && count==2)return make("string","")
  if(name=="join" && count>=1 && count<=2)return make("string","")
  if(name=="tojson" && count==1) {id=make("string","");serialized_reference[id]=reference_path[a];return id}
  if(name=="fromjson" && count==1)return make("string","")
  if(name ~ /^(format|hashfiles)$/ && count>=1)return make("string","")
  fail("unknown function or invalid function arity: " name)
 }
 if(name ~ /^(always|success|failure|cancelled)$/) {
  if(count)fail("status function takes no arguments");has_status=1
  if(name=="always")return boolean(1)
  if(!(root SUBSEP "status" in members))fail("status producer is unavailable")
  id=lookup(members[root,"status"],name);if(types[id]!="boolean")fail("status fact must be boolean");return id
 }
 if(name ~ /^(startswith|endswith|contains)$/) {
  if(count!=2)fail(name " requires two arguments")
  if(has_symbol(a) || has_symbol(b))fail("identity-dependent string comparison is unsupported")
  if(name=="contains" && types[a] ~ /^(list|projection)$/) {for(i=0;i<sizes[a];i++)if(equal(members[a,i],b))return boolean(1);return boolean(0)}
  s=fold(string(a));out=fold(string(b))
  return boolean(name=="startswith"?index(s,out)==1:name=="endswith"?substr(s,length(s)-length(out)+1)==out:index(s,out)>0)
 }
 if(name=="join") {
  if(count<1 || count>2)fail("join requires one or two arguments")
  if(types[a]!~/^(list|projection)$/) {id=make("string",string(a));symbolic[id]=has_symbol(a);return id}
  s=(count==2?string(b):",");out=""
  identity_dependent=has_symbol(a) || (count==2 && sizes[a]>1 && has_symbol(b))
  for(i=0;i<sizes[a];i++)out=out (i?s:"") string(members[a,i])
  id=make("string",out);symbolic[id]=identity_dependent;return id
 }
 if(name=="format") {
  if(count<1)fail("format requires a template");s=string(a);out="";identity_dependent=has_symbol(a)
  for(i=1;i<=length(s);i++) {
   c=substr(s,i,1)
   if((c=="{" || c=="}") && substr(s,i+1,1)==c) {out=out c;i++;continue}
   if(c=="{") {j=index(substr(s,i+1),"}");if(!j)fail("unclosed format placeholder");key=substr(s,i+1,j-1);if(key!~/^(0|[1-9][0-9]*)$/ || key+1>=count)fail("invalid format argument");out=out string(args[call_id,key+1]);if(has_symbol(args[call_id,key+1]))identity_dependent=1;i+=j}
   else if(c=="}")fail("unescaped format brace");else out=out c
  }
  id=make("string",out);symbolic[id]=identity_dependent;return id
 }
 if(name=="tojson") {if(count!=1)fail("toJSON requires one argument");id=make("string",json(a));symbolic[id]=has_symbol(a);return id}
 if(name=="fromjson") {
  if(count!=1)fail("fromJSON requires one argument")
  if(has_symbol(a))fail("identity-dependent JSON decoding requires a registered adapter")
  json_parse(string(a));return json_expression_result
 }
 if(name=="hashfiles")fail("hashFiles requires an explicit trusted producer contract")
 fail("unknown or unsupported expression function: " name)
}
