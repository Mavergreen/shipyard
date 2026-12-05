# platform: host-agnostic
# spec: scripts/policy/explain/historical-rebuild-pin.md -- bind published artifacts to one GitHub release and its directly observed tag.
BEGIN {FS=OFS="\t"}
function sha(value) {return length(value)==64 && value~/^[0-9a-f]+$/}
function commit_hash(value) {return (length(value)==40 || length(value)==64) && value~/^[0-9a-f]+$/}
$1=="scalar" {
 if(FILENAME==ARGV[2]) {
  ref_value[$2]=$4;ref_type[$2]=$3
  next
 }
 release_value[$2]=$4;release_type[$2]=$3
 if($2~/^[$]\/assets\/[0-9]+\/(name|state|browser_download_url|digest)$/) {
  split($2,path,"/")
  property[path[3],path[4]]=$4
  candidates[path[3]]=1
 }
}
END {
 git_api="https://api.github.com/repos/" repository
 page="https://github.com/" repository "/releases"
 id=release_value["$/id"]
 revision=ref_value["$/object/sha"]
 if(release_type["$/id"]!="number" || id!~/^[1-9][0-9]*$/ ||
    release_value["$/tag_name"]!=tag || release_type["$/draft"]!="boolean" || release_value["$/draft"]!="false" ||
    release_type["$/published_at"]!="string" || release_value["$/published_at"]=="" ||
    release_value["$/url"]!=git_api "/releases/" id || release_value["$/html_url"]!=page "/tag/" tag ||
    ref_value["$/ref"]!="refs/tags/" tag || ref_value["$/url"]!=git_api "/git/refs/tags/" tag ||
    ref_type["$/object/sha"]!="string" || !commit_hash(revision) ||
    ref_value["$/object/type"]!="commit" || ref_value["$/object/url"]!=git_api "/git/commits/" revision ||
    (expected!="" && revision!=expected) || release_value["$/target_commitish"]!=revision)exit 2
 for(i in candidates) {
  name=property[i,"name"]
  if(name!="SHA256SUMS" && name!=asset)continue
  digest=substr(property[i,"digest"],8)
  if(seen[name]++ || property[i,"state"]!="uploaded" ||
     property[i,"browser_download_url"]!=page "/download/" tag "/" name ||
     substr(property[i,"digest"],1,7)!="sha256:" || !sha(digest))exit 2
  recorded[name]=digest
 }
 if(seen["SHA256SUMS"]!=1 || seen[asset]!=1)exit 2
 print id,revision,recorded["SHA256SUMS"],recorded[asset]
}
