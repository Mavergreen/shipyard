# platform: BSD and GNU awk.
# spec: tests/policy-bypass-report-test.sh -- preserve exact numeric identities and report reach separately from bypass mode.
BEGIN { FS="\t";root="$" }
$1=="scalar" { value[$2]=$4;type[$2]=$3 }
$1=="list" || $1=="map" { type[$2]=$1 }
($1=="scalar" || $1=="map" || $1=="list") && $2~/^\$\/rule_sources\/[0-9]+$/ { rules[$2]=1 }
($1=="scalar" || $1=="map" || $1=="list") && $2~/^\$\/rule_sources\/[0-9]+\/bypass_candidates\/[0-9]+$/ { candidates[$2]=1 }
($1=="scalar" || $1=="map" || $1=="list") && $2~/^\$\/rule_sources\/[0-9]+\/repository_ids\/[0-9]+$/ { ids[$2]=1 }
function exact(path,kind,want) { return type[path]==kind && ("v" value[path])==("v" want) }
function positive(v) {
 return v~/^[1-9][0-9]*$/ && length(v)<=19 && (length(v)<19 || ("v" v)<=("v9223372036854775807"))
}
function identity(name,v) { print "identity\t" name "\t" v; rows++ }
function result(rule,state,reason,remedy) {
 print "result\t" rule "\t" state "\t" repo "\t" reason "\t" remedy
 rows++
 if(state=="blocked")status=2
 if(state=="fail" && status==0)status=1
}
function begin_report() {
 print "schema\tshipyard-policy/v1"
 identity("scope","supplied-exact-main-ruleset")
 identity("execution-authority","none")
 identity("observation-provenance","supplied-fleet-report")
 identity("repository",repo)
 identity("main-revision",revision)
 identity("collaborator",person_login)
 identity("collaborator-id",person_id)
 identity("ruleset-type",ruleset_type)
 identity("ruleset-id",ruleset_id)
 identity("bypass-actor-type",actor_type)
 identity("bypass-actor-id",actor_id)
 identity("expected-role",role)
 identity("expected-mode",mode)
 identity("expected-repository-ids",expected_ids)
 identity("direct-push","unproven")
 identity("readback-sha256",input_sha)
 identity("policy-sha256",policy_sha)
}
function finish() { print "end\t" rows; exit status }
function both(state,why) {
 result("bypass-mode",state,why,"collect the exact read-only ruleset and effective role observation")
 result("bypass-scope",state,why,"collect the exact read-only ruleset and effective role observation")
 finish()
}
function examine_mode(row,  path,id,t,actual) {
 if(!exact(row "/bypass_status","string","observed") ||
    (type[row "/bypass_candidates"]!="" && type[row "/bypass_candidates"]!="list")) {
  result("bypass-mode","blocked","bypass actors are unavailable in the selected ruleset","obtain readable ruleset actor metadata");return
 }
 for(path in candidates) if(index(path,row "/bypass_candidates/")==1) {
  id=value[path "/actor_id"];t=value[path "/actor_type"]
  if(type[path]!="map" || type[path "/actor_id"]!="number" || !positive(id) ||
     type[path "/actor_type"]!="string" || t!~/^(User|RepositoryRole)$/ || candidate_seen[t,id]++ ||
     type[path "/bypass_mode"]!="string" || value[path "/bypass_mode"]!~/^(always|pull_request|exempt)$/) {
   result("bypass-mode","blocked","the supplied bypass actor inventory is inconsistent","obtain complete typed ruleset actor metadata");return
  }
  if(t==actor_type && ("v" id)==("v" actor_id))actual=value[path "/bypass_mode"]
 }
 if(actual=="")result("bypass-mode","fail","the selected bypass actor is absent from this ruleset","review the exact typed actor in this ruleset")
 else if(actual!=mode)result("bypass-mode","fail","observed bypass mode " actual " differs from expected " mode,"review the selected actor mode")
 else result("bypass-mode","pass","the selected actor has configured bypass mode " mode,"-")
}
function examine_reach(row,  p,v,actual_count,kind) {
 kind=(ruleset_type=="Repository" ? "repository" : "organization-repository-ids")
 if(!exact(row "/repository_reach_status","string","observed") ||
    !exact(row "/repository_reach_kind","string",kind) || type[row "/repository_ids"]!="list") {
  result("bypass-scope","blocked","exact repository reach is unavailable","obtain the repository rule or explicit organization repository-ID selector");return
 }
 for(p in ids) if(index(p,row "/repository_ids/")==1) {
  v=value[p]
  if(type[p]!="number" || !positive(v) || actual_ids[v]++) {
   result("bypass-scope","blocked","the supplied repository reach has invalid or repeated IDs","obtain a complete explicit repository selector");return
  }
  actual_count++
 }
 if(!actual_ids[value[root "/repository_id"]] || (kind=="repository" && actual_count!=1)) {
  result("bypass-scope","blocked","repository reach is inconsistent with the exact active main ruleset","obtain a matching repository ruleset audience");return
 }
 for(v in expected) if(!actual_ids[v])different=1
 if(different || actual_count!=expected_count)
  result("bypass-scope","fail","the observed repository audience differs from the expected IDs","review scope before considering any setting change")
 else result("bypass-scope","pass","the exact repository audience matches the expected IDs","-")
}
END {
 begin_report()
 n=split(expected_ids,list,",")
 for(i=1;i<=n;i++) if(!positive(list[i]) || expected[list[i]]++)expected_bad=1
 expected_count=n
 if(!positive(person_id) || !positive(ruleset_id) || !positive(actor_id) || expected_bad ||
    (actor_type=="User" && ("v" actor_id)!=("v" person_id)))
  both("blocked","the expected IDs or actor-to-collaborator binding are invalid")
 if(!exact(root "/schema","string","fleet/v1") || !exact(root "/command","string","preflight") ||
    !exact(root "/ruleset_evidence_kind","string","main-ruleset/v1") ||
    !exact(root "/execution_authority","string","none") || !exact(root "/direct_push","string","unproven"))
  both("blocked","the supplied Fleet ruleset observation is unavailable or claims push authority")
 split(repo,parts,"/")
 if(type[root "/repository"]!="string" || tolower(value[root "/repository"])!=tolower(repo) ||
    type[root "/repository_id"]!="number" || !positive(value[root "/repository_id"]) ||
    !exact(root "/main_revision","string",revision) ||
    type[root "/collaborator"]!="string" || tolower(value[root "/collaborator"])!=tolower(person_login) ||
    !exact(root "/collaborator_id","number",person_id))
  both("blocked","the evidence does not match the selected repository main and collaborator")
 observed_role=value[root "/repo_role"]
 known["read"]="read";known["triage"]="read";known["write"]="write"
 known["maintain"]="write";known["admin"]="admin";known["none"]="none"
 if(type[root "/repo_role"]!="string" || !(observed_role in known) ||
    !exact(root "/legacy_role","string",known[observed_role]))
  both("blocked","the effective repository role is unavailable")
 if(observed_role!=role)both("fail","the observed repository role differs from the expected permission")
 if(!exact(root "/branch_rules","string","observed") || type[root "/rule_sources"]!="list")
  both("blocked","active main branch rules are unavailable")
 expected_source=(ruleset_type=="Repository" ? repo : parts[1])
 for(row in rules) {
  if(type[row]!="map" || type[row "/ruleset_id"]!="number" || !positive(value[row "/ruleset_id"]) ||
     rule_seen[value[row "/ruleset_id"]]++)
   both("blocked","the observed active ruleset inventory contains an invalid or duplicate ID")
  if(exact(row "/ruleset_id","number",ruleset_id)) {
   if(!exact(row "/source_type","string",ruleset_type) ||
      type[row "/source"]!="string" || tolower(value[row "/source"])!=tolower(expected_source))
    both("blocked","the selected ruleset has a different repository or organization source")
   selected=row
  }
 }
 if(selected=="")both("blocked","the selected ruleset is unavailable on the exact main branch")
 examine_mode(selected)
 examine_reach(selected)
 finish()
}
