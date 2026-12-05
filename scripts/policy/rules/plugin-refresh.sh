#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-plugin-refresh-test.sh -- keep the published conventions skill tied to its source revision.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1:-}" = plugin-refresh ] || exit 2
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -r "$snapshot" ] || exit 2
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-plugin-refresh.XXXXXX");trap 'rm -rf "$w"' EXIT
catalog=.claude-plugin/marketplace.json
manifest=claude-plugins/mavergreen/.claude-plugin/plugin.json
tracked() {
 awk -F '\t' -v name="$1" '$1=="subject" && $2==name && $7=="tracked"{seen=1} END{exit !seen}' "$snapshot"
}
read_model() {
 sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$1" "$w/$2.json" &&
 sh "$SELF/structured/read.sh" read-json "$w/$2.json" --out "$w/$2.tsv" &&
 sh "$SELF/structured/bind-source.sh" "$w/$2.tsv" "$w/$2.json" json
}
result() {
 printf 'schema\tshipyard-policy/v1\nresult\tplugin-refresh\t%s\t%s\t%s\t%s\nend\t1\n' "$@"
}
if ! tracked "$catalog";then
 if tracked "$manifest";then
  result blocked "$catalog" 'the tracked conventions plugin has no published catalog' 'restore the canonical marketplace'
 else
  result not-applicable . 'no tracked family plugin catalog or manifest' -
 fi
elif ! read_model "$catalog" catalog;then
 result blocked "$catalog" 'the marketplace cannot be read as frozen JSON' 'restore the valid tracked marketplace'
elif ! awk -F '\t' '$1=="scalar" && $2=="$/name" && $3=="string" && $4=="mavergreen" {found++} END{exit found!=1}' "$w/catalog.tsv";then
 if tracked "$manifest";then
  result fail "$catalog" 'the tracked conventions plugin lacks its canonical marketplace identity' 'use the mavergreen marketplace name'
 else
  result not-applicable . 'the tracked marketplace is outside the family plugin catalog' -
 fi
elif ! entry=$(awk -F '\t' '
 $1=="scalar" && $2~/^[$]\/plugins\/[0-9]+\/name$/ && $3=="string" && $4=="mavergreen" {
  path=$2;sub(/\/name$/,"",path);matches++
 }
 $1=="scalar" && $2~/^[$]\/plugins\/[0-9]+\/source$/ && $3=="string" {source[$2]=$4}
 END {if(matches!=1 || source[path "/source"]!="./claude-plugins/mavergreen")exit 1;print path}
 ' "$w/catalog.tsv");then
 result fail "$catalog" 'the family plugin source is missing, ambiguous or redirected' 'declare a single mavergreen plugin sourced from ./claude-plugins/mavergreen'
elif awk -F '\t' -v entry="$entry/version" '$2==entry {found=1} END{exit !found}' "$w/catalog.tsv";then
 result fail "$catalog" 'the marketplace pins the conventions plugin version' 'remove the plugin version field from its catalog entry'
elif ! read_model "$manifest" plugin;then
 result blocked "$manifest" 'the catalogued plugin manifest cannot be read as frozen JSON' 'restore the valid tracked plugin manifest'
elif ! awk -F '\t' '$1=="scalar" && $2=="$/name" && $3=="string" && $4=="mavergreen" {found++} END{exit found!=1}' "$w/plugin.tsv";then
 result fail "$manifest" 'the plugin manifest lacks its canonical identity' 'use the mavergreen plugin name'
elif awk -F '\t' '$2=="$/version" {found=1} END{exit !found}' "$w/plugin.tsv";then
 result fail "$manifest" 'the conventions plugin pins its version' 'remove the top-level version field'
else
 result pass "$manifest" 'canonical marketplace and plugin supply no version pin' -
fi
