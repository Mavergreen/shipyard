# platform: host-agnostic
# spec: tests/shipyard-scaffold-test.sh -- closed generator parameters are data, never product commands or approval.
BEGIN {FS="\t";manifest=(ENVIRON["SCAFFOLD_MODE"]=="manifest");want=(manifest?"shipyard-scaffold/v1":"shipyard-scaffold-facts/v1")}
NR==1 {if(NF!=2 || $1!="schema" || $2!=want)bad=1;next}
{
 if(done)bad=1
 if($1=="end") {if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n)bad=1;done=1;next}
 n++
 if(NF!=3 || $1!="identity" || seen[$2]++)bad=1
 if($2!~/^(product|versioning|upstream-version|release-model)$/ && (!manifest || $2!~/^(kind|short)$/))bad=1
 v[$2]=$3
}
END {
 kind=(manifest?v["kind"]:ENVIRON["SCAFFOLD_KIND"]);short=(manifest?v["short"]:ENVIRON["SCAFFOLD_SHORT"])
 if(!done || n!=(manifest?6:4) || kind!~/^(outside-upstream|own-upstream|no-pkg)$/ || short!~/^[a-z0-9][a-z0-9-]*$/)bad=1
 if(v["product"]!~/^[A-Za-z0-9][A-Za-z0-9 .+_-]*$/ || v["upstream-version"]!~/^[A-Za-z0-9][A-Za-z0-9.+_-]*$/)bad=1
 if(v["versioning"]!~/^(port|self-upstream-date|date-semver|counter|semver)$/ || v["release-model"]!~/^(auto-cut|deliberate)$/)bad=1
 if((kind=="outside-upstream" || v["release-model"]=="auto-cut") && v["versioning"]!="port")bad=1
 if(v["versioning"]=="counter" && v["upstream-version"]!~/^[0-9]+[.][0-9]+$/)bad=1
 if(bad) {print "scaffold: invalid or unsupported generator facts" > "/dev/stderr";exit 2}
 print "schema\tshipyard-scaffold/v1"
 print "identity\tkind\t" kind
 print "identity\tshort\t" short
 split("product versioning upstream-version release-model",keys," ")
 for(i=1;i<=4;i++)print "identity\t" keys[i] "\t" v[keys[i]]
 print "end\t6"
}
