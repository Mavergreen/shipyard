# platform: host-agnostic
# spec: tests/policy-committed-source-test.sh -- native Git tree entries and the complete current snapshot have the same tracked namespace, kinds and executable modes.
BEGIN {FS="\t"}
function encode(s) {gsub(/%/,"%25",s);return s}
FILENAME==ARGV[1] {
 if(NF!=2 || split($1,meta," ")!=3 || meta[2]!="blob" || meta[1]!~/^(100644|100755|120000)$/ || (length(meta[3])!=40 && length(meta[3])!=64) || meta[3]!~/^[a-f0-9]+$/) {unsupported=1;next}
 p=$2
 if(p=="" || p~/[\\"\r]/ || p~/^\/|\/\/|(^|\/)\.\.?($|\/)/) {unsupported=1;next}
 p=encode(p);if(p in mode)unsupported=1;mode[p]=meta[1];blob[p]=meta[3]
 next
}
$1=="subject" {
 p=$2
 if($7!="tracked" || !(p in mode)) {different=1;next}
 seen[p]++
 if(mode[p]=="120000") {if($3!="symlink")different=1}
 else {
  executable=(substr($4,length($4)-2,1)~/[1357]/)
  if($3!="file" || executable!=(mode[p]=="100755"))different=1
 }
 if(length($5)!=64 || $5~/[^a-f0-9]/)unsupported=1
 paths[++n]=p;digest[p]=$5
}
END {
 for(p in mode)if(seen[p]!=1)different=1
 if(unsupported)exit 2
 if(different)exit 1
 for(i=1;i<=n;i++)print blob[paths[i]] "\t" digest[paths[i]]
}
