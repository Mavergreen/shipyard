#!/bin/sh
# platform: host-agnostic
# spec: tests/test-evidence-ctest-test.sh -- configured commands use a bounded native CTest contract; unknown environment/dependency semantics are not assumed safe.
set -eu
[ $# = 2 ] && [ -f "$1" ] || exit 2
model=$1;suite=$2
ordinal=${suite#ctest:};ordinal=${ordinal%%:*}
case "$ordinal" in ''|*[!0-9]*)exit 2;;esac
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/ctest-contract.XXXXXX");trap 'rm -rf "$w"' EXIT
awk -F '\t' -v ordinal="$ordinal" '
 $1=="scalar" && index($2,"$/tests/" ordinal "/properties/")==1 && $2~/^[$]\/tests\/[0-9]+\/properties\/[0-9]+\/name$/ {
  if($3!="string" || $4!~/^(WORKING_DIRECTORY|SKIP_RETURN_CODE|SKIP_REGULAR_EXPRESSION|FAIL_REGULAR_EXPRESSION|WILL_FAIL|TIMEOUT|COST|PROCESSORS|LABELS|DISABLED)$/)bad=1
 } END{exit bad ? 2 : 0}
' "$model" || { echo 'test-evidence: CTest execution property requires a registered adapter' >&2;exit 2; }
awk -F '\t' -v i="$ordinal" '$1=="scalar" && index($2,"$/tests/" i "/command/")==1 {split($2,p,"/");print p[5] "\t" $4}' "$model" > "$w/arguments"
program=$(awk -F '\t' '$1==0 {print $2}' "$w/arguments" | sh "$SELF/format.sh" decode) || exit 2
argument=$(awk -F '\t' '$1==1 {print $2}' "$w/arguments" | sh "$SELF/format.sh" decode) || exit 2
[ -n "$program" ] || exit 2
entry=$program
case "${program##*/}" in sh|bash|dash)
 case "$argument" in -c|'')entry=$program;;-*)echo 'test-evidence: shell option context requires a registered adapter' >&2;exit 2;;*)entry=$argument;;esac;;
esac
will_fail=$(awk -F '\t' -v i="$ordinal" '
 $1=="scalar" && index($2,"$/tests/" i "/properties/")==1 {split($2,p,"/");if(p[6]=="name")names[p[5]]=$4;if(p[6]=="value") {types[p[5]]=$3;values[p[5]]=$4}}
 END{v="false";for(k in names)if(names[k]=="WILL_FAIL") {if(types[k]!="boolean" || values[k]!~/^(true|false)$/)exit 2;v=values[k]};print v}
' "$model") || exit 2
# spec: tests/test-evidence-ctest-status-test.sh -- raw child failure must not be inverted into an ordinary successful required observation.
[ "$will_fail" = false ] || { printf 'test-evidence: CTest WILL_FAIL requires a registered expected-exit adapter\n' >&2;exit 2; }
printf '%s' "$entry" | sh "$SELF/format.sh" encode
printf '\t%s\n' "$will_fail"
