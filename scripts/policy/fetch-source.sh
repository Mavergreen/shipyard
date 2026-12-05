#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-fetch-pinned-test.sh -- inspect one authored file through the shared native command readers.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 2 ] && [ -f "$2" ] || exit 2
path=$1;source=$2
w=$(mktemp -d "${TMPDIR:-/tmp}/fetch-source.XXXXXX");trap 'rm -rf "$w"' EXIT
force_shell() {
 awk -v check=fetch-argv -f "$SELF/../host-tools.awk" "$1" > "$w/operands" &&
 awk -f "$SELF/fetch-operands.awk" "$w/operands"
}
from_sites() {
 tab=$(printf '\t')
 while IFS="$tab" read -r kind line value;do
  case "$line" in ''|*[!0-9]*)return 2;;esac
  case "$kind" in
   shell)
    printf '%s' "$value" | sh "$SELF/format.sh" decode > "$w/command" || return 2
    force_shell "$w/command" > "$w/findings" || return 2
    awk -F '\t' -v origin="$line" 'BEGIN{OFS="\t"} {print origin+$1-1,$2}' "$w/findings";;
   image)
    printf 'image\t%s\t%s\n' "$line" "$value" > "$w/operands"
    awk -f "$SELF/fetch-operands.awk" "$w/operands" || return 2;;
   json)
    printf '%s' "$value" | sh "$SELF/format.sh" decode > "$w/json" || return 2
    rm -f "$w/exec"
    sh "$SELF/structured/read.sh" read-json "$w/json" --out "$w/exec" &&
    sh "$SELF/structured/bind-source.sh" "$w/exec" "$w/json" json || return 2
    awk -F '\t' -v origin="$line" '
     $1=="scalar" && $2=="$/0" && $3=="string" {program=$4;sub(/.*\//,"",program);print "start\t1\t" origin "\t" program;next}
     $1=="scalar" && $3=="string" && $2~/^[$]\/[1-9][0-9]*$/ {print "arg\t1\t" $4}
     END{if(program=="")exit 2;print "end\t1"}
    ' "$w/exec" > "$w/operands" &&
    awk -f "$SELF/fetch-operands.awk" "$w/operands" || return 2;;
   *)return 2;;
  esac
 done < "$w/sites"
}
case "$path" in
 *.sh|*.bash|*.bats)force_shell "$source" || exit 2;;
 *.cmake|*/CMakeLists.txt|CMakeLists.txt)
  awk -v fetch_pins=1 -f "$SELF/cmake-packager.awk" "$source" > "$w/operands" &&
  awk -f "$SELF/fetch-operands.awk" "$w/operands" || exit 2;;
 *.yml|*.yaml)
  if awk '/^[ \t]*(#|$)/ {next} {found=1;exit} END{exit found?1:0}' "$source";then exit 0;fi
  sh "$SELF/workflow/model.sh" read "$source" --out "$w/model" &&
  sh "$SELF/structured/bind-source.sh" "$w/model" "$source" yaml &&
  awk -f "$SELF/workflow/fetch-sites.awk" "$w/model" > "$w/sites" &&
  from_sites || exit 2;;
 Dockerfile*|*/Dockerfile*)
  awk -f "$SELF/fetch-dockerfile.awk" "$source" > "$w/sites" &&
  from_sites || exit 2;;
 *)exit 2;;
esac
