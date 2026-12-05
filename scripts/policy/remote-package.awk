# platform: host-agnostic
# spec: tests/policy-app-package-grants-test.sh -- evaluate Fleet's source-bound read-only package grant preview.
function package_grant(path,repo,repo_id,org_id,revision,source,role) {
 if(K[path]!="map" || !typed(path "/repository","string",repo) ||
    !typed(path "/repository_id","number",repo_id) || !typed(path "/organization_id","number",org_id) ||
    !id(path "/resource_id") || !id(path "/actor_id") ||
    T[path "/actor"]!="string" || V[path "/actor"]!~/^[A-Za-z0-9][A-Za-z0-9-]*$/ ||
    !typed(path "/resource_name","string","mavericks-vm-images") ||
    !typed(path "/source_revision","string",revision) || !typed(path "/source_digest","string",source) ||
    !typed(path "/execution_authority","string","none") || !typed(path "/complete","boolean","true") ||
    !typed(path "/observation_stage","string","browser-settings") ||
    !typed(path "/observation_status","string","observed") || T[path "/current_role"]!="string")return "blocked"
 role=V[path "/current_role"]
 if((role=="write" || role=="admin") && typed(path "/needs_change","boolean","false"))return "pass"
 if((role=="" || role=="read") && typed(path "/needs_change","boolean","true"))return "fail"
 return "blocked"
}
