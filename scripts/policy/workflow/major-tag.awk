# platform: host-agnostic
# spec: tests/move-major-tag-test.sh -- the moving tag writer consumes the successfully published version and follows the release dependencies.
BEGIN{FS="\t"}
function reject(message) {print message > "/dev/stderr";exit 1}
function has_needs(job,names, n,list,i,need,count,seen,path) {
 path=job "/needs"
 if(kind[path]!="list")return 0
 n=split(names,list," ")
 for(i=0;(path "/" i) in kind;i++) {
  if(type[path "/" i]!="string")return 0
  need=value[path "/" i]
  if(seen[need]++)return 0
  count++
 }
 if(count!=n)return 0
 for(i=1;i<=n;i++)if(!seen[list[i]])return 0
 return 1
}
function publishing(expression) {
 sub(/^\$\{\{[ \t]*/,"",expression);sub(/[ \t]*\}\}$/,"",expression)
 return expression~/^needs\.version-check\.outputs\.publishing[ \t]*==[ \t]*\047yes\047$/
}
function tag_output(expression) {
 return expression~/^\$\{\{[ \t]*needs\.version-check\.outputs\.tag[ \t]*\}\}$/
}
$1~/^(map|list|scalar)$/ {kind[$2]=$1;type[$2]=$3;if($1=="scalar")value[$2]=$4}
END {
 major="$/jobs/major-tag";publish="$/jobs/publish";steps=major "/steps"
 if(kind[major]!="map" || kind[publish]!="map")reject("the release needs its shared publish and major-tag jobs")
 if(!has_needs(major,"version-check publish") || !publishing(value[major "/if"]))
  reject("the moving tag job must await successful publish and the version decision")
 if(!has_needs(publish,"build linux scan version-check") || !publishing(value[publish "/if"]) ||
    value[publish "/uses"]!="./.github/workflows/publish-release.yml")
  reject("the shared publisher must await the build, Linux suite, scan and version check")
 if(!tag_output(value[publish "/with/version"]))reject("publication must use the shared checked release version")
 if(kind[steps]!="list" || kind[steps "/0"]!="map" || kind[steps "/1"]!="map" || (steps "/2" in kind))
  reject("the moving tag job needs a checkout and the shared writer")
 if(value[major "/runs-on"]!~/^ubuntu-/ || value[major "/permissions/contents"]!="write")
  reject("the shared writer needs its own Linux job and contents write authority")
 checkout=steps "/0";write=steps "/1"
 if(value[checkout "/uses"]!~/^actions\/checkout@/ || value[checkout "/with/fetch-depth"]!="0" ||
    value[checkout "/with/persist-credentials"]!="false")
  reject("the moving tag checkout needs full history and no persisted credentials")
 if(!tag_output(value[write "/env/RELEASE_TAG"]) ||
    value[write "/env/GH_TOKEN"]!~/^\$\{\{[ \t]*github\.token[ \t]*\}\}$/ ||
    value[write "/run"]!="sh scripts/move-major-tag.sh \"$RELEASE_TAG\"" || (write "/if" in kind))
  reject("the shared writer needs the published tag and the write job's GitHub token")
 print "the moving tag writer is gated by successful build, scan, Linux suites and publication"
}
