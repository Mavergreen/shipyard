# platform: host-agnostic
# spec: tests/policy-json-reader-test.sh and tests/policy-workflow-expressions-test.sh -- one strict JSON grammar serves structured data and fromJSON.
function json_fail(message) {fail("JSON at line " json_line ": " message)}
function json_pointer(s) {gsub(/~/,"~0",s);gsub(/\//,"~1",s);return s}
function json_ws( c) {while(json_pos<=length(json_text)) {c=substr(json_text,json_pos,1);if(c !~ /^[ \t\r\n]$/)break;if(c=="\n")json_line++;json_pos++}}
function json_hex4( s,i,n,d) {
  s=substr(json_text,json_pos,4);if(length(s)!=4)json_fail("incomplete Unicode escape")
  n=0;for(i=1;i<=4;i++) {d=index("0123456789abcdef",tolower(substr(s,i,1)))-1;if(d<0)json_fail("invalid Unicode escape");n=n*16+d}
  json_pos+=4;return n
}
function json_utf8(n) {
  if(n==0 || (n<32 && n!=9 && n!=10 && n!=13))json_fail("control character is unsupported by the policy field codec")
  if(n<128)return sprintf("%c",n)
  if(n<2048)return sprintf("%c%c",192+int(n/64),128+n%64)
  if(n<65536)return sprintf("%c%c%c",224+int(n/4096),128+int(n/64)%64,128+n%64)
  return sprintf("%c%c%c%c",240+int(n/262144),128+int(n/4096)%64,128+int(n/64)%64,128+n%64)
}
function json_raw_utf8(first, n,count,min,i,b,result) {
  if(first>=194 && first<=223) {count=1;n=first-192;min=128}
  else if(first>=224 && first<=239) {count=2;n=first-224;min=2048}
  else if(first>=240 && first<=244) {count=3;n=first-240;min=65536}
  else json_fail("invalid UTF-8 leading byte")
  result=substr(json_text,json_pos-1,1)
  for(i=1;i<=count;i++) {b=json_ordinal[substr(json_text,json_pos,1)];if(json_pos>length(json_text) || b<128 || b>191)json_fail("invalid UTF-8 continuation");result=result substr(json_text,json_pos++,1);n=n*64+b-128}
  if(n<min || n>1114111 || (n>=55296 && n<=57343))json_fail("invalid UTF-8 code point")
  return result
}
function json_string_value( out,c,e,n,low,b) {
  if(substr(json_text,json_pos++,1)!="\"")json_fail("expected quoted string")
  out=""
  while(json_pos<=length(json_text)) {
    c=substr(json_text,json_pos++,1)
    if(c=="\"")return out
    if(c=="\\") {
      e=substr(json_text,json_pos++,1)
      if(e=="\"" || e=="\\" || e=="/")out=out e
      else if(e=="n")out=out "\n"
      else if(e=="r")out=out "\r"
      else if(e=="t")out=out "\t"
      else if(e=="u") {
        n=json_hex4()
        if(n>=55296 && n<=56319) {
          if(substr(json_text,json_pos,2)!="\\u")json_fail("unpaired Unicode surrogate")
          json_pos+=2;low=json_hex4();if(low<56320 || low>57343)json_fail("invalid Unicode surrogate pair")
          n=65536+(n-55296)*1024+low-56320
        } else if(n>=56320 && n<=57343)json_fail("unpaired Unicode surrogate")
        out=out json_utf8(n)
      } else json_fail("unsupported or invalid string escape")
    } else {
      b=json_ordinal[c];if(b<32)json_fail("unescaped control character")
      if(b>=128)out=out json_raw_utf8(b);else out=out c
    }
  }
  json_fail("unterminated string")
}
function json_value(path,depth, c,key,child,start,index_value,n,v,kind) {
  if(depth>128)json_fail("structure exceeds supported nesting")
  json_ws();start=json_line;c=substr(json_text,json_pos,1)
  if(c=="{") {
    json_emit("map",path,"","",start);json_pos++;json_ws()
    if(substr(json_text,json_pos,1)=="}") {json_pos++;return}
    while(1) {
      json_ws();key=json_string_value();if(json_seen[path SUBSEP key]++)json_fail("duplicate object key")
      json_ws();if(substr(json_text,json_pos++,1)!=":")json_fail("expected colon after object key")
      child=path "/" json_pointer(key);json_value(child,depth+1);json_ws();c=substr(json_text,json_pos++,1)
      if(c=="}")return;if(c!=",")json_fail("expected object comma or end")
    }
  } else if(c=="[") {
    json_emit("list",path,"","",start);json_pos++;json_ws();index_value=0
    if(substr(json_text,json_pos,1)=="]") {json_pos++;return}
    while(1) {
      json_value(path "/" index_value++,depth+1);json_ws();c=substr(json_text,json_pos++,1)
      if(c=="]")return;if(c!=",")json_fail("expected array comma or end")
    }
  } else if(c=="\"") {v=json_string_value();kind="string"}
  else if(substr(json_text,json_pos,4)=="true") {v="true";kind="boolean";json_pos+=4}
  else if(substr(json_text,json_pos,5)=="false") {v="false";kind="boolean";json_pos+=5}
  else if(substr(json_text,json_pos,4)=="null") {v="null";kind="null";json_pos+=4}
  else {
    if(!match(substr(json_text,json_pos),/^-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?/))json_fail("expected JSON value")
    n=RLENGTH;v=substr(json_text,json_pos,n);json_pos+=n;kind="number"
  }
  json_emit("scalar",path,kind,v,start)
}
BEGIN {for(json_byte=1;json_byte<=255;json_byte++)json_ordinal[sprintf("%c",json_byte)]=json_byte}
function json_parse(input, key) {
 for(key in json_seen)delete json_seen[key]
 json_text=input;json_pos=1;json_line=1;json_value("$",0);json_ws()
 if(json_pos<=length(json_text))json_fail("trailing content after JSON value")
}
