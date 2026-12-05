# platform: host-agnostic
# spec: tests/policy-pr-build-report-test.sh -- accept one named, direct shared-CMake configure/build step from the exact applicable workflow.
BEGIN {FS="\t";context=ENVIRON["CHECK_REPORT_CONTEXT"];step=ENVIRON["CHECK_REPORT_STEP"]}
function build_recipe(source, lines,pieces,i,n,c,preset,text) {
 gsub(/%09/,"\t",source);gsub(/%0A/,"\n",source);gsub(/%0D/,"\r",source);gsub(/%25/,"%",source)
 n=split(source,lines,"\n")
 for(i=1;i<=n;i++) {
  text=lines[i];sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text)
  if(text=="" || text~/^#/)continue
  c++
  if(c==1 && text~/^shipyard-cmake[ \t]+--preset[ \t]+[A-Za-z0-9_.-]+$/) {
   preset=pieces[split(text,pieces,/[ \t]+/)]
  } else if(c==2 && text~/^shipyard-cmake[ \t]+--build[ \t]+--preset[ \t]+[A-Za-z0-9_.-]+$/) {
   if(preset!=pieces[split(text,pieces,/[ \t]+/)])return 0
  } else return 0
 }
 return c==2
}
$1~/^(map|list|scalar)$/ {
 K[$2]=$1;T[$2]=$3;V[$2]=$4
 if($2~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*$/)jobs[++n]=$2
}
END {
 if(V["$/defaults/run/shell"]!~/^(bash|sh)?$/)exit 2
 for(i=1;i<=n;i++) {
  job=jobs[i]
  name=(job "/name" in K)?V[job "/name"]:substr(job,8)
  if(name!=context)continue
  matching_jobs++
  if(V[job "/defaults/run/shell"]!~/^(bash|sh)?$/ || (job "/strategy" in K))continue
  for(j=0;((s=job "/steps/" j) in K);j++) {
   if(T[s "/name"]!="string" || V[s "/name"]!=step)continue
   names++
   plain=1
   for(p in K)if(index(p,s "/")==1 && p!=s "/name" && p!=s "/run")plain=0
   if(plain && T[s "/run"]=="string" && build_recipe(V[s "/run"]))matches++
  }
 }
 exit !(matching_jobs==1 && names==1 && matches==1)
}
