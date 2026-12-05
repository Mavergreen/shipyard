# platform: host-agnostic
# spec: tests/policy-app-package-grants-test.sh -- require provider observations for both applicable declarations.
BEGIN {FS=OFS="\t"}
function typed(path,type,want) {return K[path]=="scalar" && T[path]==type && ("@" V[path])==("@" want)}
function id(path) {return K[path]=="scalar" && T[path]=="number" && V[path]~/^[1-9][0-9]*$/}
$1~/^(map|list|scalar)$/ {K[$2]=$1;T[$2]=$3;V[$2]=$4}
END {
 if(K["$"]!="map" || !typed("$/schema","string","shipyard-app-package-grants/v1") ||
    !typed("$/execution_authority","string","none") || ("$/operations" in K) ||
    !typed("$/repository","string",repo) || !id("$/repository_id") || !id("$/organization_id") ||
    !typed("$/source_revision","string",revision) || !typed("$/source_digest","string",source) ||
    T["$/sampled_at"]!="string" || length(V["$/sampled_at"])!=20 ||
    V["$/sampled_at"]!~/^[0-9-]+T[0-9:]+Z$/)exit 2
 repo_id=V["$/repository_id"];org_id=V["$/organization_id"]
 package="not-applicable";app="not-applicable";locator="-"
 if(need_package)package=package_grant("$/package_access",repo,repo_id,org_id,revision,source)
 if(need_app) {
  app="blocked"
  if(typed("$/app_metadata/repository_id","number",repo_id) &&
     typed("$/app_metadata/organization_id","number",org_id) && T["$/app_locator"]=="string")
    locator=V["$/app_locator"]
 }
 print package,app,locator,V["$/sampled_at"]
}
