# platform: host-agnostic
# spec: tests/check-family-conventions-3-test.sh and tests/policy-cmake-user-registry-test.sh -- share source findings without evaluating the script.
shipyard_cmake_registry_read() {
  registry_probe_status=0
  registry_probe_shell=0
  case "$2" in *.sh|*.bash|*.bats) registry_probe_shell=1;; esac
  awk -v shell="$registry_probe_shell" '
    /^[[:space:]]*#/ {next}
    /[.]cmake\/package[s]/ {found=1}
    shell && /[.]cmake\// {candidate=1}
    END {exit found ? 0 : candidate ? 3 : 1}
  ' "$2" || registry_probe_status=$?
  case "$registry_probe_status" in
    0|1) return "$registry_probe_status";;
    3) ;;
    *) return 2;;
  esac
  # spec: tests/policy-cmake-user-registry-test.sh -- reuse the operand reader that preserves adjacent fragments, input redirects and expansion evidence.
  registry_probe_words=$(awk -v check=test-version-argv -f "$1" "$2") || return 2
  printf '%s\n' "$registry_probe_words" | awk -F '\t' '
    $1=="start" {cat_tool[$2]=($4=="cat" || $4=="/bin/cat" || $4=="/usr/bin/cat")}
    $1=="end" {delete cat_tool[$2]}
    ($1=="read" || ($1=="arg" && cat_tool[$2])) && $4==1 {
      path=$3
      if(sub(/^[$](HOME|[{]HOME[}])\//,"",path) && path~/^[.]cmake\/package[s](\/|$)/ && path!~/[$]/)found=1
    }
    END {exit !found}
  '
}
