# platform: host-agnostic
# spec: tests/policy-macos-job-facts-test.sh -- select runner labels and direct publisher dependencies from the typed workflow model.
BEGIN { FS=OFS="\t" }
$2~/^[$]\/jobs\/[A-Za-z_][A-Za-z0-9_-]*(\/|$)/ {
  size=split($2, path, "/")
  job=path[3]
  field=substr($2,length("$/jobs/" job)+1)
  if ($1=="map" && size==3) jobs[job]=1
  if ($1!="scalar" || $3!="string") next
  if (field~/^\/runs-on(\/[0-9]+|\/labels(\/[0-9]+)?)?$/) {
    label=tolower($4)
    if (label~/^(macos|xcode)-/) print "mac", job
    else {
      label=$4
      gsub(/[[:space:]]/, "", label)
      if (label~/^[$][{][{]matrix[.][A-Za-z_][A-Za-z0-9_.-]*[}][}]$/) {
        sub(/^[$][{][{]matrix[.]/, "", label)
        sub(/[}][}]$/, "", label)
        gsub(/[.]/, "/", label)
        print "matrix", job, "$/" label
      }
    }
  }
  if (field=="/uses" && $4~/^(Mavergreen\/shipyard|[.])\/[.]github\/workflows\/publish-release[.]ya?ml(@|$)/) publisher[job]=1
  if (field~/^\/needs(\/[0-9]+)?$/ && $4=="modern-smoke") needs_smoke[job]=1
}
END {
  if (!("modern-smoke" in jobs)) exit
  print "smoke", "modern-smoke"
  for (job in publisher) {
    published=1
    if (!needs_smoke[job]) print "unneeded", job
  }
  if (!published && !needs_smoke["publish"]) print "unneeded", "publish"
}
