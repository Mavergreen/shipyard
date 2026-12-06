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
function publisher_final_byte_replay(prepare, i,path,download,count,input,selected,quote,readers,reader_count,reader_command) {
 input="$/on/workflow_call/inputs/final-byte-replay-artifact"
 quote=sprintf("%c",39)
 selected="${{inputs.final-byte-replay-artifact!=" quote quote "}}"
 for(i=0;i<steps;i++) {
  path=prefix "/" i
  if(value[path "/with/path"]==".final-byte-replay") {download=i;count++}
  if(value[path "/id"]=="final-replay-readers") {readers=i;reader_count++}
 }
 path=prefix "/" prepare
 if(!(input in kind) && !count && !reader_count && !((path "/env/PUBLISHER_FINAL_BYTE_REPLAY") in kind))return
 if(value[input "/type"]!="string" || type[input "/default"]!="string" || value[input "/default"]!="" ||
    value[input "/required"]!="false" || count!=1 || download>=prepare)
  reject(1,"the final-byte replay input needs one separate optional download before preparing uploads")
 if(compact(value[path "/env/PUBLISHER_FINAL_BYTE_REPLAY"])!="${{inputs.final-byte-replay-artifact!=" quote quote "&&" quote ".final-byte-replay" quote "||" quote quote "}}" ||
    !same_caller_target(path "/env/PUBLISHER_FINAL_REPLAY_PRODUCT","${{inputs.product}}") ||
    !same_caller_target(path "/env/PUBLISHER_FINAL_REPLAY_MODE","${{inputs.release-mode}}") ||
    !same_caller_target(path "/env/PUBLISHER_FINAL_REPLAY_TARGET","${{inputs.target-commitish||github.sha}}"))
  reject(1,"requested final-byte replay must reach asset preparation for the checked product, mode and target")
 path=prefix "/" download
 if(tolower(value[path "/uses"])!~/^actions\/download-artifact@[^ \t]+$/ || compact(value[path "/if"])!=selected ||
    !same_caller_target(path "/with/name","${{inputs.final-byte-replay-artifact}}") ||
    !current_run_asset_input(path) || !must_succeed(path))
  reject(1,"final-byte replay inputs must come from the requested separate current-run artifact")
 path=prefix "/" readers
 reader_command="sh .shipyard/scripts/linux-prerequisites.sh && sh .shipyard/scripts/policy/final-replay-readers.sh >> \"$GITHUB_ENV\""
 if(reader_count!=1 || readers<=download || readers>=prepare || compact(value[path "/if"])!=selected ||
    version_command(value[path "/run"])!=reader_command || !must_succeed(path) || (path "/env") in kind ||
    ((path "/working-directory") in kind && value[path "/working-directory"]!=".") ||
    ((path "/shell") in kind && value[path "/shell"]!~/^(bash|sh)$/))
  reject(1,"requested final-byte replay must provide the required pinned readers before preparing uploads")
 publisher_replay_step=download+1
 publisher_replay_readers_step=readers+1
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
 publisher_final_byte_replay(prepare)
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
  if(publisher_replay_step) {
   required_publisher_case("requested-final-byte-replay",-1,"required","fixture-final-replay")
   required_publisher_case("final-byte-replay-download-refused",publisher_replay_step-1,"required","fixture-final-replay")
   required_publisher_case("final-byte-replay-readers-refused",publisher_replay_readers_step-1,"required","fixture-final-replay")
   required_publisher_case("final-byte-replay-refused",prepare,"required","fixture-final-replay")
  }
 }
 printf "\n]}\n"
}
