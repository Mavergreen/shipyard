# platform: host-agnostic
# spec: tests/policy-macos-job-facts-test.sh -- select runner labels and direct publisher dependencies from the typed workflow model.
BEGIN { FS=OFS="\t" }
$2~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*(\/|$)/ {
  size=split($2, path, "/")
  job=path[3]
  field=substr($2,length("$/jobs/" job)+1)
  if ($1=="map" && size==3) jobs[job]=1
  if (field~/^\/runs-on(\/|$)/) runners[job]=1
  if (field=="/runs-on/group") group[job]=1
  if (field=="/uses") reusable[job]=1
  if ($1!="scalar" || $3!="string") next
  if (field~/^\/runs-on(\/[0-9]+|\/labels(\/[0-9]+)?)?$/) {
    labels[job]++
    label=tolower($4)
    if (label~/^(macos|xcode)-/) print "mac", job
    else if (platforms && label~/^ubuntu-[a-z0-9.-]+$/) ubuntu[job]=1
    else {
      label=$4
      gsub(/[[:space:]]/, "", label)
      if (label~/^[$][{][{]matrix[.][A-Za-z_][A-Za-z0-9_.-]*[}][}]$/) {
        sub(/^[$][{][{]matrix[.]/, "", label)
        sub(/[}][}]$/, "", label)
        gsub(/[.]/, "/", label)
        if(platforms) matrix[job,++matrices[job]]="$/" label
        else print "matrix", job, "$/" label
      } else if(platforms && index(label,"${{"))print "unknown", job
    }
  }
  if (field=="/uses" && $4~/^(Mavergreen\/shipyard|[.])\/[.]github\/workflows\/publish-release[.]ya?ml(@|$)/) publisher[job]=1
  if (field~/^\/needs(\/[0-9]+)?$/ && $4=="modern-smoke") needs_smoke[job]=1
}
END {
  if(platforms) {
    for(job in jobs) {
      if(runners[job] && !reusable[job] && !labels[job]) print "unknown",job
      for(i=1;i<=matrices[job];i++)print "matrix",job,matrix[job,i],(labels[job]==1 && !group[job]?"single":"mixed")
      if(ubuntu[job] && labels[job]==1 && !group[job])print "linux",job
    }
    exit
  }
  if (!("modern-smoke" in jobs)) exit
  print "smoke", "modern-smoke"
  for (job in publisher) {
    published=1
    if (!needs_smoke[job]) print "unneeded", job
  }
  if (!published && !needs_smoke["publish"]) print "unneeded", "publish"
}
