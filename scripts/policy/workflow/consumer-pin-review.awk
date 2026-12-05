# platform: host-agnostic
# spec: tests/policy-consumer-pin-review-test.sh -- compare typed workflow uses and the public release and ref records without running workflow text.
BEGIN {FS=OFS="\t"}
function hex(value) {return length(value)==40 && value~/^[0-9a-f]+$/}
function key(path) {return FILENAME==ARGV[1] ? "before" SUBSEP path : "after" SUBSEP path}
mode=="intent" {
 if(NR==1) {if(NF!=2 || $1!="schema" || $2!="shipyard-consumer-pin-intent/v1") malformed=1;next}
 if(done || (NF!=3 && $1!="end")) malformed=1
 if($1=="end") {if(NF!=2 || $2!="10") malformed=1;done=1;next}
 if($1!="identity" || $3=="" || $3~/[\001-\037\177]/ || $2!~/^(base-revision|revision|sampled-at|workflow|uses|tag|commit|reason|exit-ref|exit)$/ || seen[$2]++) malformed=1
 value[$2]=$3;identities++
 next
}
mode=="workflow" {
 if($1=="scalar" && $2~/^[$]\/jobs\/[^\/]+(\/steps\/[0-9]+)?\/uses$/) {
  if($3!="string" || seen[key($2)]++) malformed=1
  record[key($2)]=$4
  node[$2]=1
 }
 next
}
mode=="evidence" && $1=="scalar" {
 origin=(FILENAME==ARGV[1]?"release":"ref")
 evidence[origin,$2]=$4
 kind[origin,$2]=$3
}
END {
 if(mode=="intent") {
  if(malformed || !done || identities!=10 || ("x" value["sampled-at"]) !~ /^x[1-9][0-9]*$/ ||
     length(value["sampled-at"])>10 || value["sampled-at"]+0>now+0 || now-value["sampled-at"]>300) exit 2
  if(value["base-revision"]!=base || value["revision"]!=revision ||
     value["workflow"]!~/^[.]github\/workflows\/[A-Za-z0-9._-]+[.](yml|yaml)$/ ||
     value["uses"]!~/^Mavergreen\/shipyard\/[.]github\/(workflows\/[A-Za-z0-9._-]+[.](yml|yaml)|actions\/[A-Za-z0-9_-]+)$/ ||
     value["tag"]!~/^v1[.]0[.](0|[1-9][0-9]*)$/ || !hex(value["commit"]) ||
     value["reason"]!~/[^ ]/ || value["exit-ref"]!="@v1" || value["exit"]!~/[^ ]/) exit 1
  print value["workflow"],value["uses"],value["tag"],value["commit"],value["reason"],value["exit"]
 } else if(mode=="workflow") {
  if(malformed) exit 2
  for(path in node) {
   previous=record["before",path]; proposed=record["after",path]
   if(previous==usage "@v1" && proposed==usage "@" tag) changed++
   else if(previous!=proposed && (tolower(previous)~/^mavergreen\/shipyard\// || tolower(proposed)~/^mavergreen\/shipyard\//)) other++
  }
  exit !(changed==1 && !other)
 } else if(mode=="evidence") {
  if(kind["release","$/id"]!="number" || kind["release","$/published_at"]!="string" ||
     kind["release","$/draft"]!="boolean" || kind["release","$/prerelease"]!="boolean" ||
     kind["release","$/immutable"]!="boolean" || kind["ref","$/object/type"]!="string") exit 2
  id=evidence["release","$/id"]
  repo="https://api.github.com/repos/Mavergreen/shipyard"
  if(id!~/^[1-9][0-9]*$/ || evidence["release","$/tag_name"]!=tag ||
     evidence["release","$/target_commitish"]!=commit ||
     evidence["release","$/published_at"]!~/^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/ ||
     evidence["release","$/draft"]!="false" || evidence["release","$/prerelease"]!="false" ||
     evidence["release","$/html_url"]!="https://github.com/Mavergreen/shipyard/releases/tag/" tag ||
     evidence["release","$/url"]!=repo "/releases/" id ||
     evidence["ref","$/ref"]!="refs/tags/" tag || evidence["ref","$/url"]!=repo "/git/refs/tags/" tag) exit 1
  if(evidence["ref","$/object/type"]!="commit") exit 2
  if(evidence["ref","$/object/sha"]!=commit || evidence["ref","$/object/url"]!=repo "/git/commits/" commit) exit 1
  print id,evidence["release","$/immutable"]
 } else exit 2
}
