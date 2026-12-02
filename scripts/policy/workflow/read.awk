# platform: host-agnostic
# spec: tests/policy-workflow-reader-test.sh -- source-located YAML 1.2 workflow subset; unsupported constructs fail closed.
BEGIN {for(byte=1;byte<=255;byte++)ordinal[sprintf("%c",byte)]=byte}
function validate_utf8(s, i,b,n,c,min,j,nextbyte) {
 for(i=1;i<=length(s);i++) {
  b=ordinal[substr(s,i,1)];if(b<128)continue
  if(b>=194 && b<=223) {c=1;n=b-192;min=128}
  else if(b>=224 && b<=239) {c=2;n=b-224;min=2048}
  else if(b>=240 && b<=244) {c=3;n=b-240;min=65536}
  else fail("invalid UTF-8 leading byte")
  for(j=1;j<=c;j++) {nextbyte=ordinal[substr(s,++i,1)];if(nextbyte<128 || nextbyte>191)fail("invalid UTF-8 continuation");n=n*64+nextbyte-128}
  if(n<min || n>1114111 || (n>=55296 && n<=57343))fail("invalid UTF-8 code point")
 }
}
function fail(message) {failed=1;print "yaml-reader: " source ":" line ": " message > "/dev/stderr";exit 2}
function encode(s) {gsub(/%/,"%25",s);gsub(/\t/,"%09",s);gsub(/\r/,"%0D",s);gsub(/\n/,"%0A",s);return s}
function pointer(s) {gsub(/~/,"~0",s);gsub(/\//,"~1",s);return s}
function trim(s) {sub(/^[ \t]+/,"",s);sub(/[ \t]+$/,"",s);return s}
function indent(s, n) {match(s,/^ */);n=RLENGTH;if(substr(s,n+1,1)=="\t")fail("tab indentation is unsupported");return n}
function emit(kind,path,value,type,at) {if(kind=="scalar")print kind "\t" encode(path) "\t" type "\t" encode(value) "\t" at;else print kind "\t" encode(path) "\t" at}
# A quote begins a quoted scalar only at a token boundary, never in a shell apostrophe.
function clean(s, j,c,q,escape,out,prev,expect,flowdepth) {
 q="";out="";escape=0;expect=1;flowdepth=0
 for(j=1;j<=length(s);j++) {
  c=substr(s,j,1);prev=(j==1?"":substr(s,j-1,1))
  if(q!="") {
   out=out c
   if(q=="\"" && c=="\\" && !escape) {escape=1;continue}
   if(c==q && !escape) {if(q=="\047" && substr(s,j+1,1)==q) {out=out q;j++} else q=""}
   escape=0;continue
  }
  if(c=="#" && (j==1 || prev ~ /[ \t]/))break
  if((c=="\"" || c=="\047") && expect) {q=c;expect=0}
  else if(c==":" && (substr(s,j+1,1) ~ /[ \t]/ || flowdepth>0))expect=1
  else if((c=="[" || c=="{") && expect) {flowdepth++;expect=1}
  else if(c=="," && flowdepth>0)expect=1
  else if((c=="]" || c=="}") && flowdepth>0) {flowdepth--;expect=0}
  else if(c=="-" && expect && substr(s,j+1,1) ~ /[ \t]/)expect=1
  else if(c !~ /[ \t]/)expect=0
  out=out c
 }
 return trim(out)
}
function colon(s, j,c,q,escape,level,prev) {
 q="";escape=0;level=0
 for(j=1;j<=length(s);j++) {
  c=substr(s,j,1);prev=(j==1?"":substr(s,j-1,1))
  if(q!="") {if(q=="\"" && c=="\\" && !escape) {escape=1;continue};if(c==q && !escape) {if(q=="\047" && substr(s,j+1,1)==q)j++;else q=""};escape=0;continue}
  if((c=="\"" || c=="\047") && (j==1 || prev ~ /[ \t\[{:,-]/)) {q=c;continue}
  if(c=="[" || c=="{")level++
  if(c=="]" || c=="}")level--
  if(c==":" && level==0 && (j==length(s) || substr(s,j+1,1) ~ /[ \t]/))return j
 }
 return 0
}
function skip() {while(idx<=total && clean(lines[idx])=="")idx++;line=idx}
function scalar_value(s, c,j,out,e,tail) {
 s=trim(s);c=substr(s,1,1)
 if(c=="\047" || c=="\"") {
  out=""
  for(j=2;j<=length(s);j++) {
   e=substr(s,j,1)
   if(e==c) {
    if(c=="\047" && substr(s,j+1,1)==c) {out=out c;j++;continue}
    tail=trim(substr(s,j+1));if(tail!="")fail("content after quoted scalar")
    scalar_type="string";return out
   }
   if(c=="\"" && e=="\\") {
    e=substr(s,++j,1)
    if(e=="n")e="\n";else if(e=="t")e="\t";else if(e=="r")e="\r"
    else if(e!="\\" && e!="\"" && e!="/")fail("unsupported double-quoted escape")
   }
   out=out e
  }
  fail("unterminated quoted scalar")
 }
 if(s ~ /^[&*!%@`]/ || s ~ /^[-?:]([ \t]|$)/ || s ~ /^[\[\]{}]/)fail("unsupported scalar syntax")
 if(s ~ /:[ \t]/)fail("colon followed by space in a plain scalar")
 scalar_type="string"
 if(s=="" || s=="~" || s=="null" || s=="Null" || s=="NULL") {scalar_type="null";return "null"}
 if(s ~ /^(true|True|TRUE|false|False|FALSE)$/) {scalar_type="boolean";return tolower(s)}
 if(s ~ /^-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?$/)scalar_type="number"
 return s
}
function key_value(s, result) {result=scalar_value(s);if(scalar_type!="string")fail("mapping keys must be strings");if(result=="<<")fail("YAML merge keys are unsupported");return result}
function member(path,key, at,child) {child=path "/" pointer(key);if(seen[child]++)fail("duplicate mapping key " key);return child}
function flow_ws() {while(substr(flow,fp,1) ~ /[ \t\n]/ && fp<=length(flow))fp++}
function flow_token(stopcolon, start,c,q,escape) {
 flow_ws();start=fp;c=substr(flow,fp,1)
 if(c=="\047" || c=="\"") {
  q=c;fp++
  while(fp<=length(flow)) {c=substr(flow,fp++,1);if(q=="\"" && c=="\\") {fp++;continue};if(c==q) {if(q=="\047" && substr(flow,fp,1)==q) {fp++;continue};return substr(flow,start,fp-start)}}
  fail("unterminated flow quote")
 }
 while(fp<=length(flow)) {c=substr(flow,fp,1);if(c ~ /[,\]}]/ || (stopcolon && c==":"))break;fp++}
 if(fp==start)fail("missing flow value")
 return trim(substr(flow,start,fp-start))
}
function flow_value(path,depth, c,kind,key,child,value,n) {
 if(depth>128)fail("structure exceeds supported nesting")
 flow_ws();c=substr(flow,fp,1)
 if(c=="{" || c=="[") {
  kind=(c=="{"?"map":"list");emit(kind,path,"","",line);fp++;flow_ws();n=0
  if(substr(flow,fp,1)==(kind=="map"?"}":"]")) {fp++;return}
  while(1) {
   if(kind=="map") {value=flow_token(1);key=key_value(value);if(value !~ /^[\047\"]/ && substr(flow,fp+1,1) !~ /[ \t\n]/)fail("plain flow keys require a separated colon");flow_ws();if(substr(flow,fp++,1)!=":")fail("missing flow mapping colon");child=member(path,key,line)} else child=path "/" n++
   flow_value(child,depth+1);flow_ws();c=substr(flow,fp++,1)
   if(c==(kind=="map"?"}":"]"))return
   if(c!=",")fail("missing flow comma or closing delimiter")
   flow_ws();if(substr(flow,fp,1)==(kind=="map"?"}":"]")) {fp++;return}
  }
 }
 key=flow_token(0);if(key !~ /^[\047\"]/ && key ~ /[\[\]{}]/)fail("reserved flow character in plain scalar");value=scalar_value(key);emit("scalar",path,value,scalar_type,line)
}
function block_scalar(path,header,parent, at,j,b,contentind,style,chomp,s,out,lastmore,more,blank,pending,k,hastext) {
 at=line;style=substr(header,1,1);chomp="";contentind=-1
 header=substr(header,2)
 for(j=1;j<=length(header);j++) {s=substr(header,j,1);if(s=="+" || s=="-") {if(chomp!="")fail("duplicate chomping indicator");chomp=s} else if(s ~ /^[1-9]$/) {if(contentind!=-1)fail("duplicate block indent");contentind=parent+s} else fail("unsupported block scalar header")}
 b=idx
 if(contentind<0) {
  for(j=idx;j<=total;j++)if(lines[j] !~ /^ *$/) {contentind=indent(lines[j]);break}
  if(contentind<0 || contentind<=parent)contentind=parent+1
 }
 out="";lastmore=0;blank=0
 while(idx<=total) {
  s=lines[idx];line=idx
  if(s !~ /^ *$/ && indent(s)<contentind)break
  if(s ~ /^ *$/)content="";else content=substr(s,contentind+1)
  more=(content ~ /^ /)
  if(style=="|" || out=="")out=out content "\n"
  else {
   if(content!="" && !more && !lastmore && !blank)sub(/\n$/," ",out)
   else if(content!="" && !more && !lastmore && blank && hastext)sub(/\n$/,"",out)
   out=out content "\n"
  }
  blank=(content=="");if(content!="") {lastmore=more;hastext=1};idx++
 }
 if(chomp=="-")sub(/\n+$/,"",out)
 else if(chomp!="+") {sub(/\n+$/,"",out);if(hastext)out=out "\n"}
 emit("scalar",path,out,"string",at);line=at
}
function value(path,text,parent,depth, at,v,nexttext,cont) {
 if(depth>128)fail("structure exceeds supported nesting")
 text=clean(text);at=line
 if(text=="") {
  skip()
  if(idx<=total && (indent(lines[idx])>parent || (indent(lines[idx])==parent && clean(lines[idx]) ~ /^-([ \t]|$)/)))block(path,indent(lines[idx]),depth+1)
  else emit("scalar",path,"null","null",at)
  return
 }
 if(text ~ /^[|>]/) {block_scalar(path,text,parent);return}
 if(text ~ /^[\[{]/) {flow=text;fp=1;flow_value(path,depth+1);flow_ws();if(fp<=length(flow))fail("trailing flow content");return}
 # Plain continuation is folded; continuation cannot introduce a mapping or sequence.
 while(idx<=total && lines[idx] !~ /^ *$/ && indent(lines[idx])>parent) {
  nexttext=clean(lines[idx]);if(nexttext=="")break
  if(colon(nexttext) || nexttext ~ /^-([ \t]|$)/)fail("unexpected indentation after scalar")
  text=text " " nexttext;idx++
 }
 v=scalar_value(text);emit("scalar",path,v,scalar_type,at)
}
function pair(path,text,parent,depth, pos,key,child) {
 pos=colon(text);if(!pos)fail("expected mapping key and colon")
 key=key_value(trim(substr(text,1,pos-1)));child=member(path,key,line)
 value(child,substr(text,pos+1),parent,depth+1)
}
function block(path,base,depth, text,islist,n,at,pos,rest,child,mapbase,more) {
 if(depth>128)fail("structure exceeds supported nesting")
 skip();at=idx;text=clean(substr(lines[idx],base+1));islist=(text ~ /^-([ \t]|$)/)
 emit(islist?"list":"map",path,"","",at);n=0
 while(idx<=total) {
  skip();if(idx>total || indent(lines[idx])<base)return
  line=idx;if(indent(lines[idx])!=base)fail("inconsistent indentation")
  text=clean(substr(lines[idx],base+1))
  if(islist) {
   if(text !~ /^-([ \t]|$)/)return
   child=path "/" n++;match(text,/^- */);mapbase=base+RLENGTH;rest=substr(text,RLENGTH+1);idx++
   if(colon(rest)) {
    emit("map",child,"","",line);pair(child,rest,mapbase,depth+1)
    while(1) {skip();if(idx>total || indent(lines[idx])<mapbase)break;line=idx;if(indent(lines[idx])!=mapbase)fail("inconsistent sequence mapping indentation");more=clean(substr(lines[idx],mapbase+1));idx++;pair(child,more,mapbase,depth+1)}
   } else value(child,rest,base,depth+1)
  } else {
   if(text ~ /^-([ \t]|$)/)return
   idx++;pair(path,text,base,depth+1)
  }
 }
}
{line=NR;validate_utf8($0);if($0 ~ /[\001-\010\013\014\016-\037\177]/)fail("unsupported control character");lines[++total]=$0;sub(/\r$/,"",lines[total])}
END {
 if(failed)exit 2
 idx=1;skip();if(idx>total)fail("empty workflow")
 if(clean(lines[idx])=="---") {idx++;skip()}
 if(indent(lines[idx])!=0)fail("root must begin at column one")
 block("$",0,0);skip();if(idx<=total)fail("unexpected trailing YAML content")
}
