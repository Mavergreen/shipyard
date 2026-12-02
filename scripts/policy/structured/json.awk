# platform: host-agnostic
# spec: tests/policy-json-reader-test.sh -- complete source-located JSON values, duplicate keys and malformed input never disappear.
function fail(message) {print "json-reader: " source ":" line ": " message > "/dev/stderr"; exit 2}
function encode(s) {gsub(/%/,"%25",s);gsub(/\t/,"%09",s);gsub(/\n/,"%0A",s);gsub(/\r/,"%0D",s);return s}
function pointer(s) {gsub(/~/,"~0",s);gsub(/\//,"~1",s);return s}
function ws( c) {while(pos<=length(text)) {c=substr(text,pos,1);if(c !~ /^[ \t\r\n]$/)break;if(c=="\n")line++;pos++}}
function hex4( s,i,n,d) {
  s=substr(text,pos,4);if(length(s)!=4)fail("incomplete Unicode escape")
  n=0;for(i=1;i<=4;i++) {d=index("0123456789abcdef",tolower(substr(s,i,1)))-1;if(d<0)fail("invalid Unicode escape");n=n*16+d}
  pos+=4;return n
}
function utf8(n) {
  if(n==0 || (n<32 && n!=9 && n!=10 && n!=13))fail("control character is unsupported by the policy field codec")
  if(n<128)return sprintf("%c",n)
  if(n<2048)return sprintf("%c%c",192+int(n/64),128+n%64)
  if(n<65536)return sprintf("%c%c%c",224+int(n/4096),128+int(n/64)%64,128+n%64)
  return sprintf("%c%c%c%c",240+int(n/262144),128+int(n/4096)%64,128+int(n/64)%64,128+n%64)
}
function raw_utf8(first, n,count,min,i,b,result) {
  if(first>=194 && first<=223) {count=1;n=first-192;min=128}
  else if(first>=224 && first<=239) {count=2;n=first-224;min=2048}
  else if(first>=240 && first<=244) {count=3;n=first-240;min=65536}
  else fail("invalid UTF-8 leading byte")
  result=substr(text,pos-1,1)
  for(i=1;i<=count;i++) {b=ordinal[substr(text,pos,1)];if(pos>length(text) || b<128 || b>191)fail("invalid UTF-8 continuation");result=result substr(text,pos++,1);n=n*64+b-128}
  if(n<min || n>1114111 || (n>=55296 && n<=57343))fail("invalid UTF-8 code point")
  return result
}
function string_value( out,c,e,n,low,b) {
  if(substr(text,pos++,1)!="\"")fail("expected quoted string")
  out=""
  while(pos<=length(text)) {
    c=substr(text,pos++,1)
    if(c=="\"")return out
    if(c=="\\") {
      e=substr(text,pos++,1)
      if(e=="\"" || e=="\\" || e=="/")out=out e
      else if(e=="n")out=out "\n"
      else if(e=="r")out=out "\r"
      else if(e=="t")out=out "\t"
      else if(e=="u") {
        n=hex4()
        if(n>=55296 && n<=56319) {
          if(substr(text,pos,2)!="\\u")fail("unpaired Unicode surrogate")
          pos+=2;low=hex4();if(low<56320 || low>57343)fail("invalid Unicode surrogate pair")
          n=65536+(n-55296)*1024+low-56320
        } else if(n>=56320 && n<=57343)fail("unpaired Unicode surrogate")
        out=out utf8(n)
      } else fail("unsupported or invalid string escape")
    } else {
      b=ordinal[c];if(b<32)fail("unescaped control character")
      if(b>=128)out=out raw_utf8(b);else out=out c
    }
  }
  fail("unterminated string")
}
function value(path,depth, c,key,child,start,index_value,n,v,kind) {
  if(depth>128)fail("structure exceeds supported nesting")
  ws();start=line;c=substr(text,pos,1)
  if(c=="{") {
    print "map\t" encode(path) "\t" start;pos++;ws()
    if(substr(text,pos,1)=="}") {pos++;return}
    while(1) {
      ws();key=string_value();if(seen[path SUBSEP key]++)fail("duplicate object key")
      ws();if(substr(text,pos++,1)!=":")fail("expected colon after object key")
      child=path "/" pointer(key);value(child,depth+1);ws();c=substr(text,pos++,1)
      if(c=="}")return;if(c!=",")fail("expected object comma or end")
    }
  } else if(c=="[") {
    print "list\t" encode(path) "\t" start;pos++;ws();index_value=0
    if(substr(text,pos,1)=="]") {pos++;return}
    while(1) {
      value(path "/" index_value++,depth+1);ws();c=substr(text,pos++,1)
      if(c=="]")return;if(c!=",")fail("expected array comma or end")
    }
  } else if(c=="\"") {v=string_value();kind="string"}
  else if(substr(text,pos,4)=="true") {v="true";kind="boolean";pos+=4}
  else if(substr(text,pos,5)=="false") {v="false";kind="boolean";pos+=5}
  else if(substr(text,pos,4)=="null") {v="null";kind="null";pos+=4}
  else {
    if(!match(substr(text,pos),/^-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?/))fail("expected JSON value")
    n=RLENGTH;v=substr(text,pos,n);pos+=n;kind="number"
  }
  print "scalar\t" encode(path) "\t" kind "\t" encode(v) "\t" start
}
BEGIN {for(i=1;i<=255;i++)ordinal[sprintf("%c",i)]=i;text=""}
{text=text $0 "\n"}
END {pos=1;line=1;value("$",0);ws();if(pos<=length(text))fail("trailing content after JSON value")}
