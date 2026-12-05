# platform: host-agnostic
# spec: tests/policy-grandfather-burndown-test.sh -- parse exact grandfather subjects and bind standalone entries to their registered repository.
function repository(text) {return text~/^[a-zA-Z0-9][a-zA-Z0-9_.-]*$/}
function workflow_job(text) {return text~/^[A-Za-z0-9_.-]+[.]ya?ml:[A-Za-z_][A-Za-z0-9_-]*$/}
function tracked_path(text) {return text!~/^\/|(^|\/)\.\.?($|\/)|\/\// && text~/[^[:space:]]/}
function valid_subject(check, owner, subject) {
 if(check=="macos-runner" || check=="linux-gate")return workflow_job(subject)
 if(check=="modern-smoke" || check=="smoke-gate")return subject=="release.yml:modern-smoke"
 if(check=="packager" || check=="artifact-conformance" || check=="unchecked-subshell" || check=="toolchain-names")
  return tracked_path(subject)
 if(check=="cxxabi")
  return tracked_path(subject) && subject~/^(usr\/local\/mavergreen|Applications|Library)\//
 if(check=="standalone")
  return subject!="drydock" && registered[subject]==owner
 return 0
}
FILENAME==ARGV[1] {
 if(NF==3 && $1!~/^#/)registered[$1]=$3
 next
}
{
 if(NF!=3 || $0!=$1 " " $2 " " $3 || !repository($2) || !valid_subject($1,$2,$3))invalid=1
 if(previous!="" && "row:" $0<="row:" previous)invalid=1
 previous=$0
}
END {exit invalid?1:0}
