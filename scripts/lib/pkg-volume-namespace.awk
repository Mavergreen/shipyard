# platform: host-agnostic
# spec: tests/policy-pkg-volume-test.sh -- every installed payload path has one unambiguous owner, with shared equal-mode directories and no file/link ancestors.
FILENAME==ARGV[1] {synthetic[$0]=1;next}
function conflict(path) {
 if(!reported[path]++)print "pkg_read: conflicting installed volume entry " path > "/dev/stderr"
 bad=1
}
{
 if(NF!=4) {bad=1;next}
 if($1 in kind && (kind[$1]!="dir" || $2!="dir" || mode[$1]!=$3))conflict($1)
 kind[$1]=$2;mode[$1]=$3;target[$1]=$4
}
END {
 for(p in synthetic) {
  if(p in kind){if(kind[p]!="dir")bad=1}
  else {kind[p]="dir";mode[p]="755";target[p]="-"}
 }
 for(p in kind) {
  parent=p
  while(parent!=".") {
   if(parent~/\//)sub(/\/[^\/]*$/,"",parent);else parent="."
   if(!(parent in kind) || kind[parent]!="dir")bad=1
  }
  print p "\t" kind[p] "\t" mode[p] "\t" target[p]
 }
 exit bad ? 1 : 0
}
