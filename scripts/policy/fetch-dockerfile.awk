# platform: host-agnostic
# spec: tests/policy-fetch-pinned-test.sh -- parse active FROM and RUN instructions without evaluating Dockerfile text.
function encode(text) {
 gsub(/%/,"%25",text);gsub(/\t/,"%09",text);gsub(/\r/,"%0D",text);gsub(/\n/,"%0A",text)
 return text
}
function instruction(text, n,words,i) {
 sub(/^[ \t]*/,"",text)
 n=split(text,words,/[ \t]+/)
 if(toupper(words[1])=="FROM"){
  for(i=2;i<=n && words[i]~/^--/;i++);
  if(i<=n)print "image\t" start "\t" encode(words[i])
 } else if(toupper(words[1])=="RUN") {
  sub(/^[^ \t]+[ \t]+/,"",text)
  while(sub(/^--(mount|network|security|device)=[^ \t]+[ \t]+/,"",text));
  if(text~/^\[/)print "json\t" start "\t" encode(text)
  else if(text~/^<</)print "opaque\t" start "\t" encode(text)
  else print "shell\t" start "\t" encode(text)
 }
}
/^[ \t]*#/ || /^[ \t]*$/ {next}
{
 if(accumulated=="")start=FNR
 if(sub(/\\[ \t]*$/,"")) {accumulated=accumulated $0 " ";next}
 instruction(accumulated $0)
 accumulated=""
}
END {if(accumulated!="")exit 2}
