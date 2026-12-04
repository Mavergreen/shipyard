# platform: host-agnostic
# spec: tests/policy-shell-contracts-test.sh -- identify guest inputs inside actual workflow steps through the structured YAML reader.
BEGIN {FS=OFS="\t"}
$1~/^(scalar|map|list)$/ {
  path=$2
  kind[path]=$1
  if ($1=="scalar") {type[path]=$3;value[path]=$4}
  line[path]=$NF
  if (path~/^\$\/jobs\/[^\/]+\/steps\/[0-9]+$/) steps[++n]=path
}
function static_string(path) {
  if (kind[path]!="scalar" || type[path]!="string" || value[path]~/\$\{\{/ || value[path]=="") {
    bad=1
    return ""
  }
  return value[path]
}
function emit(path) {
  if (!(path in kind))return
  if (kind[path]!="scalar" || type[path]!="string") {bad=1;return}
  print line[path],value[path]
}
END {
  for(i=1;i<=n;i++) {
    step=steps[i]
    if (kind[step]!="map") {bad=1;continue}
    if ((step "/uses") in kind) {
      use=tolower(static_string(step "/uses"))
      if (use~/^mavergreen\/mavericks-vm@[^[:space:]]+$/) {
        emit(step "/with/prepare")
        emit(step "/with/run")
      }
      continue
    }
    if (!((step "/run") in kind))continue
    job=step;sub(/\/steps\/[0-9]+$/,"",job)
    shell=step "/shell"
    if (!(shell in kind))shell=job "/defaults/run/shell"
    if (!(shell in kind))shell="$/defaults/run/shell"
    if (shell in kind && static_string(shell)~/^mavericks([[:space:]]|$)/)
      emit(step "/run")
  }
  exit bad ? 2 : 0
}
