# platform: host-agnostic
# spec: tests/shipyard-scaffold-test.sh -- closed generator parameters are data, never product commands or approval.
BEGIN {FS="\t";manifest=(ENVIRON["SCAFFOLD_MODE"]=="manifest");want=(manifest?"shipyard-scaffold/v1":"shipyard-scaffold-facts/v1")
 line_fields = "repository line-basis group renovate-package renovate-datasource"
 optional_fields = "renovate-dependency renovate-tag-prefix shared-port-version"
 split(line_fields, line_keys, " ")
 split(optional_fields, optional_keys, " ")
}
NR==1 {if(NF!=2 || $1!="schema" || $2!=want)bad=1;next}
{
 if(done)bad=1
 if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n)bad=1;done=1;next}
 n++
 if(NF!=3 || $1!="identity" || seen[$2]++)bad=1
 if($2=="skill-discovery" && manifest)discovery_count++
 else if($2=="build-host")target_count++
 else if(index(" " line_fields " " optional_fields " ", " " $2 " ") && $2!="")line_count++
 else if($2!~/^(product|versioning|upstream-version|release-model)$/ && (!manifest || $2!~/^(kind|short)$/))bad=1
 v[$2]=$3
}
END {
 kind=(manifest?v["kind"]:ENVIRON["SCAFFOLD_KIND"]);short=(manifest?v["short"]:ENVIRON["SCAFFOLD_SHORT"])
 if(!done || n!=(manifest?6:4)+line_count+target_count+discovery_count || kind!~/^(outside-upstream|own-upstream|no-pkg|shared-port)$/ || short!~/^[a-z0-9][a-z0-9-]*$/)bad=1
 if(v["product"]!~/^[A-Za-z0-9][A-Za-z0-9 .+_-]*$/ || v["upstream-version"]!~/^[A-Za-z0-9][A-Za-z0-9.+_-]*$/)bad=1
 if(v["versioning"]!~/^(port|self-upstream-date|date-semver|counter|semver)$/ || v["release-model"]!~/^(auto-cut|deliberate)$/)bad=1
 if((kind=="outside-upstream" || v["release-model"]=="auto-cut") && v["versioning"]!="port")bad=1
 if(v["versioning"]=="counter" && v["upstream-version"]!~/^[0-9]+[.][0-9]+$/)bad=1
 if(discovery_count && v["skill-discovery"]!="mavergreen-marketplace")bad=1
 if(target_count && (kind~/^(no-pkg|shared-port)$/ || v["build-host"]!~/^(linux|modern-macos)$/))bad=1
 if(kind=="shared-port" &&
    (short!~/^[a-z0-9]([a-z0-9-]*[a-z0-9])?-port$/ || v["versioning"]!="semver" || v["release-model"]!="deliberate" ||
     v["upstream-version"]!~/^[0-9]+[.][0-9]+[.][0-9]+$/))bad=1
 if(line_count) {
   if(kind!="outside-upstream" || !derive_line(v["upstream-version"],v["line-basis"],line))bad=1
   if(v["repository"]!~/^Mavergreen\/[a-z0-9]([a-z0-9-]*[a-z0-9])?-[0-9]+$/ ||
      substr(v["repository"], length(v["repository"]) - length(line["line"])) != "-" line["line"])bad=1
   if(v["group"]!~/^[a-z0-9][a-z0-9-]*$/ || v["group"]~/-$/)bad=1
   if("renovate-dependency" in seen && (v["renovate-dependency"]!~/^[a-z0-9][a-z0-9-]*$/ ||
      v["renovate-dependency"]~/-$/))bad=1
   if("renovate-tag-prefix" in seen && v["renovate-tag-prefix"]!~/^[A-Za-z0-9_-]+$/)bad=1
   if("shared-port-version" in seen && v["shared-port-version"]!~/^[0-9]+[.][0-9]+[.][0-9]+$/)bad=1
   if(v["renovate-datasource"]=="golang-version") {
      if(v["renovate-package"]!="go" || "renovate-tag-prefix" in seen)bad=1
   } else if(v["renovate-datasource"]~/^github-(tags|releases)$/) {
      if(v["renovate-package"]!~/^[A-Za-z0-9][A-Za-z0-9-]*\/[A-Za-z0-9_.-]+$/ ||
         v["renovate-package"]~/\/([.]|[.][.])$/)bad=1
   } else bad=1
 }
 if(bad) {print "scaffold: invalid or unsupported generator facts" > "/dev/stderr";exit 2}
 print "schema\tshipyard-scaffold/v1"
 print "identity\tkind\t" kind
 print "identity\tshort\t" short
 split("product versioning upstream-version release-model",keys," ")
 for(i=1;i<=4;i++)print "identity\t" keys[i] "\t" v[keys[i]]
 if(line_count) {
   for(i=1;i<=5;i++)print "identity\t" line_keys[i] "\t" v[line_keys[i]]
   for(i=1;i<=3;i++)if(optional_keys[i] in seen)print "identity\t" optional_keys[i] "\t" v[optional_keys[i]]
 }
 if(target_count)print "identity\tbuild-host\t" v["build-host"]
 if(!manifest || discovery_count)print "identity\tskill-discovery\tmavergreen-marketplace"
 print "end\t" 6+line_count+target_count+(!manifest || discovery_count)
}
