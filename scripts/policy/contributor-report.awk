# platform: BSD and GNU awk.
# spec: tests/policy-contributor-report-test.sh -- join the exact receipt to a named actor and retain the provider association as separate evidence.
BEGIN { FS="\t" }
$1=="scalar" { type[$2]=$3; value[$2]=$4 }
function exact(name, kind, wanted, p) {
 p="$/" name
 return type[p]==kind && ("v" value[p])==("v" wanted)
}
function positive(v) {
 return v~/^[1-9][0-9]*$/ && length(v)<=19 && (length(v)<19 || ("v" v)<=("v9223372036854775807"))
}
function identity(key,val) { print "identity\t" key "\t" val; records++ }
function emit(status,message,remedy,code) {
 print "schema\tshipyard-policy/v1"
 identity("scope","supplied-contributor-role")
 identity("execution-authority","none")
 identity("observation-provenance","supplied-fleet-report")
 identity("repository",repo)
 identity("repository-id",repository_id)
 identity("thread",kind ":" number)
 identity("thread-id",thread_id)
 identity("actor-login",actor)
 identity("actor-id",actor_id)
 identity("author-association",association)
 identity("effective-role",role)
 identity("expected-role",expect)
 identity("grant-source","unproven")
 identity("direct-push","unproven")
 identity("readback-sha256",input_sha)
 identity("policy-sha256",policy_sha)
 print "result\tcontributor-role\t" status "\t" repo "\t" message "\t" remedy
 print "end\t" records+1
 exit code
}
function blocked(message) { emit("blocked",message,"collect matching read-only Fleet contributor evidence",2) }
END {
 repository_id=thread_id=association=role="-"
 if(!exact("schema","string","fleet/v1") || !exact("command","string","preflight") || !exact("execution_authority","string","none"))
  blocked("the supplied Fleet contributor report is unavailable or claims execution authority")
 endpoint=(kind=="pull" ? "pull" : "issues")
 if(type["$/repository"]!="string" || tolower(value["$/repository"])!=tolower(repo) ||
    type["$/repository_id"]!="number" || !positive(value["$/repository_id"]) ||
    !exact("thread_kind","string",kind) || !exact("thread_number","number",number) || !positive(number) ||
    type["$/thread_id"]!="number" || !positive(value["$/thread_id"]) ||
    !exact("thread_url","string","https://github.com/" value["$/repository"] "/" endpoint "/" number))
  blocked("the receipt does not match the exact repository and thread")
 repository_id=value["$/repository_id"];thread_id=value["$/thread_id"]
 if(type["$/actor_login"]!="string" || tolower(value["$/actor_login"])!=tolower(actor) ||
    !exact("actor_id","number",actor_id) || !positive(actor_id) || !exact("actor_type","string","User"))
  blocked("the receipt does not match the exact human actor")
 if(!exact("grant_source","string","unproven") || !exact("direct_push","string","unproven"))
  blocked("the supplied scope requires unproven grant source and direct push")
 if(type["$/author_association"]!="string" ||
    value["$/author_association"] !~ /^(COLLABORATOR|CONTRIBUTOR|FIRST_TIMER|FIRST_TIME_CONTRIBUTOR|MANNEQUIN|MEMBER|NONE|OWNER)$/)
  blocked("the author association is unavailable")
 association=value["$/author_association"]
 if(!exact("role_status","string","observed")) {
  state=value["$/role_status"]
  if(type["$/role_status"]=="string" && state~/^(denied|cannot-read|transient)$/ && !("$/effective_role" in type))
   blocked("the effective role observation is " state)
  blocked("the effective role observation is unavailable")
 }
 if(type["$/effective_role"]!="string" || value["$/effective_role"] !~ /^(read|triage|write|maintain|admin|none)$/)
  blocked("the receipt does not identify a supported built-in repository role")
 role=value["$/effective_role"]
 if(role!=expect)
  emit("fail","observed effective role " role " differs from expected " expect,
     "review the named contributor role before considering any grant",1)
 emit("pass","the exact human thread receipt matches the expected repository role " expect,"-",0)
}
