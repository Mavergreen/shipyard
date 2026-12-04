# platform: host-agnostic
# spec: tests/policy-build-output-ignore-test.sh -- resolve literal CMake output paths against their checkout directories.
BEGIN{FS="\t"}
function relative(cwd,location, parts,n,i,depth,component,out) {
 sub(/^\$[{]sourceDir[}]\//,"",location)
 if(location!~/^[A-Za-z0-9_.+ -][A-Za-z0-9_.+\/ -]*$/)return ""
 if(cwd=="root")cwd="."
 n=split(cwd "/" location,parts,"/")
 depth=0
 for(i=1;i<=n;i++) {
  component=parts[i]
  if(component=="" || component==".")continue
  if(component=="..") {if(!depth)return "";depth--;continue}
  parts[++depth]=component
 }
 for(i=1;i<=depth;i++)out=out (i==1?"":"/") parts[i]
 return depth?out:"."
}
NF==2 {
 directory=relative($1,$2)
 if(directory!="")print directory
}
