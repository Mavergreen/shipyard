#!/bin/sh
# platform: host-agnostic
# spec: tests/shipyard-scaffold-test.sh -- verify the generated source archive and notes consume the single checked release tag.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
SCRIPTS=$SELF/..
[ "$#" = 5 ] && [ -d "$1" ] && [ -f "$2" ] && [ -f "$3" ] && [ -f "$4" ] || exit 2
root=$1;snapshot=$2;workflow=$3;model=$4;product=$5
printf '%s\n' "$product" | awk '/^[a-z0-9][a-z0-9-]*$/ {n++} END{exit !(NR==1 && n==1)}' || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/source-port-version.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$SELF/structured/bind-source.sh" "$model" "$workflow" yaml || exit 2
sh "$SELF/rules/release-version-programs.sh" "$workflow" > "$w/programs" || exit 2
awk -F '\t' -v product="$product" '
 $1=="release-version.sh" {
  all++
  if($2==product && $3~/^[$]\/jobs\/version-check\/steps\/[0-9]+$/)selected++
 }
 $1~/^(resolve-version|self-upstream-version|shipyard-version|version)[.]sh$/ {alternate++}
 END{exit !(all==1 && selected==1 && !alternate)}
' "$w/programs" || exit 2
sed -e "s/@port@/$product/g" -e 's/@display@/Source Port/g' \
 "$SCRIPTS/templates/scaffold-port-release.yml.in" > "$w/template.yml"
sh "$SELF/workflow/model.sh" read "$w/template.yml" --out "$w/template" || exit 2
awk -f "$SELF/workflow/source-port-version.awk" "$w/template" "$model" || exit 2
sh "$SELF/freeze-input.sh" "$root" "$snapshot" build/source-archive.sh "$w/archive" || exit 2
sed "s/@port@/$product/g" "$SCRIPTS/templates/scaffold-port-archive.sh.in" > "$w/expected-archive"
cmp -s "$w/archive" "$w/expected-archive" || exit 2
