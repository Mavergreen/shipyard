#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-plugin-install-test.sh -- require an enabled user installation from actual CLI inventory.
#   usage: plugin-install.sh PLUGIN_LIST_JSON
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
if [ "$#" -ne 1 ] || [ ! -f "$1" ] || [ ! -r "$1" ] || [ -L "$1" ];then
 echo 'plugin-install: supply a regular JSON inventory from claude plugin list --json' >&2
 exit 2
fi
input=$1
case "$input" in /*);;*)input=$PWD/$input;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-plugin-install.XXXXXX");trap 'rm -rf "$w"' EXIT
if ! cp "$input" "$w/inventory" ||
   ! sh "$SELF/structured/read.sh" read-json "$w/inventory" --out "$w/model" > "$w/reader-out" 2> "$w/reader-error" ||
   ! sh "$SELF/structured/bind-source.sh" "$w/model" "$w/inventory" json ||
   ! cmp -s "$input" "$w/inventory";then
 echo 'plugin-install: cannot verify a complete, unchanged JSON inventory' >&2
 exit 2
fi
status=0
awk -F '\t' '
 $1=="list" && $2=="$" {root++}
 $1~/^(map|list|scalar)$/ && $2~/^[$]\/[0-9]+$/ {
   if($1=="map")row[$2]=1;else malformed=1
 }
 $1=="scalar" && $2~/^[$]\/[0-9]+\/(id|scope|enabled|version|installPath)$/ {
   field=$2; sub(/^.*\//,"",field); prefix=$2; sub(/\/[^\/]+$/,"",prefix)
   type[prefix,field]=$3; value[prefix,field]=$4
 }
 END{
   if(root!=1 || malformed)exit 2
   for(item in row) {
    if(type[item,"id"]!="string" || value[item,"id"]=="")exit 2
    if(value[item,"id"]!="mavergreen@mavergreen")continue
    if(type[item,"scope"]!="string" || value[item,"scope"]!~/^(user|project|local|managed|session)$/ ||
       type[item,"enabled"]!="boolean" || type[item,"version"]!="string" || value[item,"version"]=="" ||
       type[item,"installPath"]!="string" || value[item,"installPath"]=="")exit 2
    scope=value[item,"scope"]
    if(scope=="user") {users++; if(value[item,"enabled"]=="true")enabled++}
    else additional++
   }
   if(users>1)exit 2
   if(users!=1 || enabled!=1 || additional)exit 1
 }
' "$w/model" || status=$?
case "$status" in
 0)echo 'plugin-install: mavergreen@mavergreen is enabled at user scope';;
 1)echo 'plugin-install: enable a single user-scope installation of mavergreen@mavergreen' >&2;;
 *)echo 'plugin-install: the installation inventory is incomplete or ambiguous' >&2;status=2;;
esac
exit "$status"
