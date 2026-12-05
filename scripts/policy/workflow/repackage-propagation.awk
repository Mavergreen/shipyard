# platform: host-agnostic
# spec: tests/policy-ingredient-propagation-test.sh -- the shared workflow transports exactly one authoritative ingredient decision on main.
BEGIN {FS="\t"}
function reject_repackage_transport(message) {print message > "/dev/stderr";exit 3}
function transport_trim(text) {
 sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text)
 return text
}
function transport_expression(text) {
 text=transport_trim(text)
 if(text~/^[$][{][{].*[}][}]$/)return transport_trim(substr(text,4,length(text)-5))
 return ""
}
function transport_required(step, condition) {
 condition=transport_trim(value[step "/if"])
 return (condition=="" || condition=="success()" || condition=="${{success()}}") &&
  (!(step "/continue-on-error" in kind) ||
   (type[step "/continue-on-error"]=="boolean" && value[step "/continue-on-error"]=="false"))
}
function verify_repackage_setup(job, checkout,install,transport, node,ref,repository,target) {
 if(kind[job "/steps"]!="list" || kind[checkout]!="map" || kind[install]!="map" ||
    kind[transport]!="map" || (job "/steps/3") in kind)
  reject_repackage_transport("the shared job must select one checkout, install, and decision-to-dispatch step")
 if(!transport_required(checkout) || !transport_required(install) || !transport_required(transport))
  reject_repackage_transport("checkout, install, and transport must be required in their authored order")
 if(kind["$/env"]!="" || kind[job "/env"]!="" || kind["$/defaults"]!="" || kind[job "/defaults"]!="" ||
    kind[job "/strategy"]!="" || kind[job "/container"]!="" || kind[job "/services"]!="")
  reject_repackage_transport("the shared repackage job overrides its supported checkout or execution environment")
 if(tolower(value[checkout "/uses"])!~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/ ||
    value[checkout "/with/fetch-depth"]!="0" || value[checkout "/with/persist-credentials"]!="false")
  reject_repackage_transport("the ingredient comparison requires the complete same-run checkout with credentials disabled")
 ref=value[checkout "/with/ref"];repository=value[checkout "/with/repository"]
 if((ref!="" && ref!="${{github.sha}}") || (repository!="" && repository!="${{github.repository}}") ||
    value[checkout "/with/path"]!~/^[.]?$/)
  reject_repackage_transport("the decision must compare commits from the original source checkout")
 target=value[install "/uses"]
 if(tolower(target)!~/^mavergreen\/shipyard\/[.]github\/actions\/install@v1([.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*))?$/ ||
    target!~/\/[.]github\/actions\/install@v1/)
  reject_repackage_transport("the shared install must precede the ingredient decision")
 if((checkout "/run") in kind || (install "/run") in kind || (transport "/uses") in kind ||
    value[transport "/working-directory"]!~/^[.]?$/ || value[transport "/shell"]!~/^(sh|bash)?$/)
  reject_repackage_transport("the shared transport must execute shell in the selected checkout")
 for(node in kind)
  if(index(node,transport "/env/")==1 &&
     substr(node,length(transport "/env/")+1)!~/^(GH_TOKEN|OWN_UPSTREAM_PATHS|BEFORE|DISPATCH_WORKFLOW|DISPATCH_FIELD)$/)
   reject_repackage_transport("the transport has an unsupported environment binding")
 if(transport_expression(value[transport "/env/GH_TOKEN"])!="github.token" ||
    transport_expression(value[transport "/env/OWN_UPSTREAM_PATHS"])!="inputs.own-upstream-paths" ||
    transport_expression(value[transport "/env/BEFORE"])!="github.event.before" ||
    transport_expression(value[transport "/env/DISPATCH_WORKFLOW"])!="inputs.dispatch-workflow" ||
    transport_expression(value[transport "/env/DISPATCH_FIELD"])!="inputs.dispatch-field")
  reject_repackage_transport("the decision and transport must consume the exact caller inputs and pre-push binding")
}
function transport_shape(line) {
 gsub(/echo "[^"$`\\]*"/,"echo \"message\"",line)
 return line
}
function valid_repackage_transport(body, lines,n,i,line,step,expected) {
 expected[++step]="set -eu"
 expected[++step]="SCR=\"${SHIPYARD_SCRIPTS:-}\""
 expected[++step]="[ -d \"$SCR\" ] || { echo \"::error::SHIPYARD_SCRIPTS unset -- this workflow needs install@v1 first\"; exit 1; }"
 expected[++step]="case \"$DISPATCH_WORKFLOW\" in"
 expected[++step]="\047\047|[-.]*|*[!A-Za-z0-9_.-]*) echo \"::error::release dispatch needs a workflow filename\"; exit 1 ;;"
 expected[++step]="*.yml|*.yaml) ;;"
 expected[++step]="*) echo \"::error::release dispatch needs a YAML workflow filename\"; exit 1 ;;"
 expected[++step]="esac"
 expected[++step]="if ! printf \047%s\\n\047 \"$DISPATCH_FIELD\" | awk \047"
 expected[++step]="/^[A-Za-z_][A-Za-z0-9_-]*=true$/ {valid++}"
 expected[++step]="END {exit NR!=1 || valid!=1}"
 expected[++step]="\047; then"
 expected[++step]="echo \"::error::release dispatch needs one boolean input set to true\"; exit 1"
 expected[++step]="fi"
 expected[++step]="before=\"$BEFORE\"; case \"$before\" in \047\047|0000000000000000000000000000000000000000) before=\"HEAD~1\";; esac"
 expected[++step]="CHANGED=\"$(git diff --no-renames --name-only \"$before\" HEAD --)\"; export CHANGED"
 expected[++step]="[ -n \"$CHANGED\" ] || { echo \"decision: SKIP=no-changed-paths\"; exit 0; }"
 expected[++step]="BEFORE=\"$before\"; export BEFORE"
 expected[++step]="out=\"$(sh \"$SCR/repackage-decision.sh\")\""
 expected[++step]="echo \"decision: $out\""
 expected[++step]="case \"$out\" in"
 expected[++step]="DISPATCH) ;;"
 expected[++step]="SKIP=*) exit 0 ;;"
 expected[++step]="*) echo \"::error::unrecognized repackage decision; refusing to dispatch\"; exit 1 ;;"
 expected[++step]="esac"
 expected[++step]="echo \"dispatching $DISPATCH_WORKFLOW on main with -f $DISPATCH_FIELD\""
 expected[++step]="gh workflow run \"$DISPATCH_WORKFLOW\" --repo \"$GITHUB_REPOSITORY\" --ref main -f \"$DISPATCH_FIELD\""
 n=split(body,lines,"\n");step=0
 for(i=1;i<=n;i++) {
  line=transport_trim(lines[i])
  if(line=="" || (line~/^#/ && (step<9 || step>=12)))continue
  if(transport_shape(line)!=transport_shape(expected[++step]))return 0
 }
 return step in expected && !((step+1) in expected)
}
$1~/^(map|list|scalar)$/ {
 path=decode($2);kind[path]=$1;type[path]=$3;value[path]=decode($4)
 if(path~/^[$]\/jobs\/[^\/]+$/)jobs++
 if(path~/^[$]\/on\/[^\/]+$/)events++
}
END {
 job="$/jobs/repackage"
 if(jobs!=1 || kind[job]!="map" || events!=1 || kind["$/on/workflow_call"]!="map")
  reject_repackage_transport("the shared transport must have one repackage job and one workflow-call trigger")
 guard=transport_trim(value[job "/if"])
 if(transport_expression(guard)!="")guard=transport_expression(guard)
 if(guard!~/^github[.]event_name[ \t]*==[ \t]*'push'[ \t]*&&[ \t]*github[.]ref[ \t]*==[ \t]*'refs\/heads\/main'$/)
  reject_repackage_transport("the shared job must be limited to a push to main")
 if(kind[job "/permissions"]!="map" || value[job "/permissions/actions"]!="write")
  reject_repackage_transport("the shared job needs actions write to dispatch")
 for(node in kind)
  if(index(node,job "/permissions/")==1 && node!=job "/permissions/actions" && value[node]!~/^(read|none)$/)
   reject_repackage_transport("the shared job grants unrelated write authority")
 fields="$/on/workflow_call/inputs/"
 if(value[fields "dispatch-workflow/type"]!="string" || value[fields "dispatch-field/type"]!="string" ||
    value[fields "own-upstream-paths/type"]!="string" ||
    value[fields "dispatch-workflow/default"]!="release.yml" ||
    value[fields "dispatch-field/default"]!="local_release=true" ||
    type[fields "own-upstream-paths/default"]!="string" || value[fields "own-upstream-paths/default"]!="")
  reject_repackage_transport("the shared inputs must default to the local-release boolean on release.yml")
 for(node in kind)
  if(index(node,fields)==1 && node~/\/required$/ &&
     (type[node]!="boolean" || value[node]!="false"))
   reject_repackage_transport("the defaults must be usable when the caller omits the optional inputs")
 transport=job "/steps/2"
 verify_repackage_setup(job,job "/steps/0",job "/steps/1",transport)
 if(type[transport "/run"]!="string" || !valid_repackage_transport(value[transport "/run"]))
  reject_repackage_transport("the authored transport must dispatch the selected workflow on main only after the shared decision says DISPATCH")
}
