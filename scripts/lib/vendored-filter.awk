# platform: host-agnostic
# spec: tests/vendored-trees-test.sh -- filter only the caller's already verified vendored scope list.
BEGIN {
 count=split(ENVIRON["SHIPYARD_VENDORED_SCOPES"],trees,"\n")
 for(i=1;i<=count;i++) {
  sub(/ [^ ]+$/,"",trees[i])
  if(trees[i]!="")scope[trees[i]]=1
 }
}
{
 path=$0
 sub(/^.*\t/,"",path)
 for(directory in scope)
  if(path==directory || index(path,directory "/")==1)next
 print
}
