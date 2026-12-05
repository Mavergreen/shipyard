# platform: host-agnostic
# spec: tests/policy-publisher-assets-test.sh -- the body and upload paths must come from successful verified asset preparation.
function absent_or_false(path) {
 return !(path in kind) || (type[path]~/^(boolean|string)$/ && value[path]=="false")
}
function publisher_asset_step(path, command) {
 command="sh .shipyard/scripts/prepare-release-assets.sh .caller dist \"$NOTES\" \"$VERSION\" \"$ASSETS\" \"$CHECKSUMS\""
 if(version_command(value[path "/run"])!=command || !must_succeed(path) ||
    !same_caller_target(path "/env/NOTES","${{inputs.notes-file}}") ||
    !same_caller_target(path "/env/VERSION","${{inputs.version}}") ||
    !same_caller_target(path "/env/ASSETS","${{inputs.assets}}") ||
    !same_caller_target(path "/env/CHECKSUMS","${{inputs.checksums}}") ||
    ((path "/working-directory") in kind && value[path "/working-directory"]!=".") ||
    ((path "/shell") in kind && value[path "/shell"]!~/^(bash|sh)$/))
  reject(1,"the required assets step must prepare the complete declared artifact and versioned notes")
}
function current_run_asset_input(path, key,inputs) {
 inputs=path "/with/"
 for(key in kind)if(index(key,inputs)==1 && key!=inputs "name" && key!=inputs "path")return 0
 return 1
}
function publisher_assets( i,path,download_count,download,prepare_count,prepare,default_asset,default_checksum,target) {
 default_asset="$/on/workflow_call/inputs/assets/default"
 default_checksum="$/on/workflow_call/inputs/checksums/default"
 if(type[default_asset]!="string" || value[default_asset]!="required" ||
    type[default_checksum]!="boolean" || value[default_checksum]!="true")
  reject(1,"shared releases must require assets and generate checksums by default")
 for(i=0;i<steps;i++) {
  path=prefix "/" i
  if(value[path "/id"]=="assets") {
   publisher_asset_step(path)
   prepare=i;prepare_count++
  }
  if(value[path "/with/path"]=="dist") {
   if(tolower(value[path "/uses"])!~/^actions\/download-artifact@[^ \t]+$/ ||
      !same_caller_target(path "/with/name","${{inputs.artifact}}") || !current_run_asset_input(path) || !must_succeed(path))
    reject(1,"the selected release artifact must be downloaded from this run into the prepared directory")
   download=i;download_count++
  }
 }
 if(!attempts || download_count!=1 || prepare_count!=1 || download>=prepare || prepare>=attempt[1])
  reject(1,"the publisher needs one required artifact download and asset gate before publication")
 required_publisher_gate[download]=required_publisher_gate[prepare]=1
 if(check=="notes-only-declared") {
  target="${{inputs.target-commitish||github.sha}}"
  path="$/on/workflow_call/inputs/assets/type"
  if(type[path]!="string" || value[path]!="string")reject(1,"notes only must be an explicit assets input")
  publisher_checkouts(target,prepare)
 }
 for(i=1;i<=attempts;i++) {
  path=prefix "/" attempt[i] "/with"
  if(value[path "/fail_on_unmatched_files"]!="true" ||
     type[path "/fail_on_unmatched_files"]!~/^(boolean|string)$/ ||
     !same_caller_target(path "/files","${{steps.assets.outputs.files}}") ||
     !same_caller_target(path "/body_path","dist/${{inputs.notes-file}}") ||
     !absent_or_false(path "/generate_release_notes") || !absent_or_false(path "/append_body") ||
     (path "/body") in kind || ((path "/working_directory") in kind && value[path "/working_directory"]!="."))
   reject(1,"every publication must require every prepared upload and use the same checked notes")
  if(check=="notes-only-declared" && !same_caller_target(path "/target_commitish",target))
   reject(1,"the declaration checkout must match every publication target")
  is_release[attempt[i]]=1
 }
 printf "{\"cases\":[\n"
 if(check=="notes-only-declared") {
  required_publisher_case("declared-notes-only",-1,"none")
  required_publisher_case("declaration-refused",prepare,"none")
  required_publisher_case("target-checkout-fails",caller_checkout,"none")
  required_publisher_case("helper-checkout-fails",helper_checkout,"none")
 } else {
  required_publisher_case("versioned-release-body",-1)
  required_publisher_case("download-refused",download)
  required_publisher_case("asset-preparation-refused",prepare)
 }
 printf "\n]}\n"
}
