# platform: host-agnostic
# spec: tests/ingredient-pins-test.sh and tests/repackage-decision-test.sh -- own upstream selectors have the same meaning in generated notes and dispatch.
function own_selectors(raw, owners, excluded,    fields,n,i,entry,path,count) {
 n=split(raw,fields,/[ \t\r\n]+/)
 count=0
 for(i=1;i<=n;i++) {
  if(fields[i]=="")continue
  if(fields[i]!~/^[A-Za-z0-9_.-]+(\/[A-Za-z0-9_.-]+)*(:[A-Z][A-Z0-9_]*)?$/ ||
     fields[i] ~ /(^|\/)\.\.?(\/|:|$)/) {
   own_error="invalid own-upstream path or key: " fields[i];return -1
  }
  split(fields[i],entry,":");path=entry[1]
  if(path in excluded && excluded[path]!=entry[2]) {
   own_error="conflicting own-upstream selectors for " path;return -1
  }
  if(!(path in excluded))owners[++count]=fields[i]
  excluded[path]=entry[2]
 }
 return count
}
